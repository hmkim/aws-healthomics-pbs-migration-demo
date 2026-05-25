# Architecture

This page explains the **before/after** topology of the demo and how Nextflow
maps PBS concepts onto AWS HealthOmics primitives at runtime.

## Pipeline shape (BEFORE → AFTER)

```mermaid
flowchart LR
    subgraph PBS["PBS HPC (BEFORE)"]
        direction TB
        P1[01_fastp.pbs<br/>qsub] -->|afterok| P2[02_bwa_align.pbs<br/>qsub]
        P2 -->|afterok| P3[03_multiqc.pbs<br/>qsub]
    end
    subgraph NF["Nextflow on HealthOmics (AFTER)"]
        direction TB
        N1[FASTP<br/>process] --> N2[BWA_MEM2_ALIGN<br/>process]
        N2 --> N3[MULTIQC<br/>process]
    end
    PBS -. "translation" .-> NF
```

Both halves implement the same scientific pipeline:
**paired-end FASTQ → adapter-trim → align to reference → aggregate QC**.
The only thing that changes between the two halves is the orchestration layer.

## Cloud topology

```mermaid
flowchart TB
    subgraph User["User local machine"]
        D[Docker]
        A[AWS CLI]
    end
    subgraph AWS
        subgraph ECR
            E1[fastp<br/>Pattern A: mirror]
            E2[bwa-mem2-samtools<br/>Pattern C: multi-stage]
            E3[multiqc<br/>Pattern B: single-stage]
        end
        S3[(S3 bucket<br/>inputs/ outputs/)]
        IAM[OmicsDemoRole]
        subgraph HO["HealthOmics"]
            WF[Workflow]
            R[Run]
        end
    end
    D -->|build & push| ECR
    A -->|setup-aws.sh| IAM
    A -->|setup-aws.sh| S3
    A -->|setup-aws.sh| ECR
    A -->|deploy-workflow.sh| WF
    A -->|start-run.sh| R
    R --> HO
    HO -->|reads| S3
    HO -->|reads| ECR
    HO -->|reads| IAM
    HO -->|writes| S3
```

## Concept-by-concept translation table

| PBS artifact | Nextflow equivalent | HealthOmics |
|---|---|---|
| `pbs/config/params.sh` | `params { }` block in `nextflow/nextflow.config` | Run parameters JSON |
| `01_fastp.pbs` body | `process FASTP { script: ... }` in `modules/fastp.nf` | Task definition |
| `02_bwa_align.pbs` body | `process BWA_MEM2_ALIGN { ... }` in `modules/bwa_mem2_align.nf` | Task definition |
| `03_multiqc.pbs` body | `process MULTIQC { ... }` in `modules/multiqc.nf` | Task definition |
| `#PBS -l select=1:ncpus=8:mem=16gb` | `cpus 8` / `memory '16 GB'` directives | `omics.c.2xlarge` instance |
| `module load fastp/1.3.3` | `container 'ECR_URI'` | Private ECR repo |
| `submit.sh` with `qsub -W depend=afterok:` | `workflow { FASTP \| BWA_MEM2_ALIGN \| MULTIQC }` | DAG inferred from channels |
| `data/samples/`, `data/reference/` | `Channel.fromPath(...)` / `path` inputs | S3 URIs in run input JSON |
| `${OUTPUT_DIR}` | `publishDir` directive | S3 `outputUri` of the run |
| `qstat` to monitor | `nextflow log` / web report | `aws omics get-run` / CloudWatch |

## How `Channel.fromPath` glob works on S3

The `BWA_MEM2_ALIGN` process needs the FASTA plus all six bwa-mem2 / samtools
index files in the same task work directory. The clean idiom is:

```groovy
reference_ch = Channel
    .fromPath(params.reference_fasta + '*')
    .collect()
```

When `params.reference_fasta = 's3://.../NC_001422.1.fasta'`, the glob
`s3://.../NC_001422.1.fasta*` matches:

```
NC_001422.1.fasta
NC_001422.1.fasta.0123
NC_001422.1.fasta.amb
NC_001422.1.fasta.ann
NC_001422.1.fasta.bwt.2bit.64
NC_001422.1.fasta.fai
NC_001422.1.fasta.pac
```

`.collect()` waits for all matches and emits them as a single value
channel — every `BWA_MEM2_ALIGN` task receives the full bundle.

The FASTA basename inside the task is derived in Groovy:

```groovy
def fasta_name = file(params.reference_fasta).name
```

We deliberately do **not** discover it with a shell glob like
`fasta=$(ls *.fasta)` because that interacts badly with `set -euo pipefail`
when no file matches a glob pattern.

## How `publishDir` maps to the run's `outputUri`

```groovy
process FASTP {
    publishDir "${params.outdir}/${sample_id}/trimmed", mode: 'copy'
    // ...
}
```

When HealthOmics executes the workflow it sets `params.outdir` to a
HealthOmics-managed mount, and on completion it copies that mount to the run's
`outputUri`. From the user's perspective the resulting S3 layout is:

```
s3://<bucket>/<prefix>/outputs/<runId>/sample01/
├── trimmed/      sample01.fastp.{json,html}, sample01_R{1,2}.trimmed.fastq.gz
├── aligned/      sample01.sorted.bam{,.bai}, sample01.flagstat.txt
└── multiqc/      sample01_multiqc.html, sample01_multiqc_data/
```

## Why three container patterns?

Real-world bioinformatics workloads draw containers from three completely
different supply chains, and any production migration has to deal with all
three. The three pattern sub-folders under [`containers/`](../containers)
demonstrate each in isolation so a customer can lift the relevant one into
their own repo without taking the others.

| Pattern | Used for | Trade-off |
|---|---|---|
| **A — Docker Hub mirror** ([fastp](../containers/fastp/)) | Off-the-shelf community tools you trust upstream | Fastest, but you inherit upstream's choices |
| **B — Single-stage Dockerfile** ([multiqc](../containers/multiqc/)) | Pure-Python / pure-Node tools where compilation is unnecessary | Easiest custom build, but image gets all the runtime's deps |
| **C — Multi-stage Dockerfile** ([bwa-mem2-samtools](../containers/bwa-mem2-samtools/)) | Tools that need compilation, or where you want to consolidate two binaries | Smallest runtime, but most setup cost |
