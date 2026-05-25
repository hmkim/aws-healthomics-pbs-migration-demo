# aws-healthomics-pbs-migration-demo

> Migrate a real three-step genomics pipeline from a PBS HPC scheduler to a
> Nextflow workflow running on AWS HealthOmics — side-by-side, end-to-end,
> reproducible.

[![License: MIT-0](https://img.shields.io/badge/License-MIT--0-yellow.svg)](LICENSE)
[![Nextflow](https://img.shields.io/badge/nextflow-%E2%89%A525.10-23aa62.svg)](https://www.nextflow.io/)
[![HealthOmics](https://img.shields.io/badge/AWS-HealthOmics-FF9900.svg)](https://aws.amazon.com/omics/)

## What this demo shows

A complete, working example of converting an existing on-prem PBS pipeline
into a HealthOmics-ready Nextflow workflow:

1. The **same three-step pipeline** is implemented twice — once as PBS job
   scripts in [`pbs/`](pbs/), once as a Nextflow DSL2 workflow in
   [`nextflow/`](nextflow/) — so the conversion is line-by-line obvious.
2. **Three contrasting container patterns** in [`containers/`](containers/),
   covering the realistic mix any team will face: a Docker Hub mirror, a
   single-stage custom Dockerfile, and a multi-stage build-from-source
   Dockerfile.
3. **Tiny but real test data** — PhiX174 (NCBI `NC_001422.1`, 5,386 bp) plus
   2,000 deterministically simulated paired-end reads — committed directly to
   the repo so the demo runs end-to-end without external data.
4. **Manual reproducibility** — every step is a single `bash scripts/<file>.sh`
   invocation; no CI is required, no hidden state.
5. The final HealthOmics run is verified live; the actual `flagstat` output
   from that run is preserved at
   [`docs/images/sample01.flagstat.txt`](docs/images/sample01.flagstat.txt).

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

```mermaid
flowchart TB
    subgraph User["User local machine"]
        D[Docker]
        A[AWS CLI]
    end
    subgraph AWS
        subgraph ECR
            E1[fastp<br/>Pattern A]
            E2[bwa-mem2-samtools<br/>Pattern C]
            E3[multiqc<br/>Pattern B]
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

See [`docs/architecture.md`](docs/architecture.md) for a deeper dive.

## Tool versions

| Tool | Version | Why this version |
|---|---|---|
| Nextflow | 25.10.0 (DSL 2) | Latest version supported by HealthOmics; pinned via `manifest.nextflowVersion = '!>=25.10'` |
| fastp | 1.3.3 | Latest stable from OpenGene/fastp |
| bwa-mem2 | 2.2.1 | Active successor to classic `bwa`; same output, ~1.3–3× faster |
| samtools | 1.23 | Latest source release from htslib.org |
| MultiQC | 1.35 | Latest stable from MultiQC/MultiQC |

## Prerequisites

| Dependency | Minimum version |
|---|---|
| Docker Engine | 25.x |
| AWS CLI v2 | 2.15+ |
| bash | 4+ |
| Python | 3.10+ |
| zip | any |
| Nextflow CLI *(optional, for local validation)* | 25.10.0 |

Full list, IAM policy, and cost notes in
[`docs/prerequisites.md`](docs/prerequisites.md).

## Quickstart

```bash
# 1. Configure
cp config.env.example config.env
$EDITOR config.env                                    # set ACCOUNT_ID / REGION / BUCKET / etc.

# 2. Provision AWS resources (idempotent)
bash scripts/setup-aws.sh                             # S3 prefix + IAM role + 3 ECR repos

# 3. Build & push the three container images
bash scripts/build-and-push.sh all                    # mirror fastp; build + push bwa-mem2 / multiqc

# 4. Generate test-data indices and upload to S3
bash scripts/index-reference.sh                       # bwa-mem2 index + samtools faidx
bash scripts/upload-test-data.sh                      # s3 sync test-data/ -> bucket

# 5. Register the workflow with HealthOmics
bash scripts/deploy-workflow.sh                       # writes WORKFLOW_ID to .deploy.env

# 6. Run + watch
bash scripts/start-run.sh && bash scripts/watch-run.sh
```

A clean run takes **~10 minutes** total: ~3 minutes to mirror/build/push
images, a few seconds for `setup-aws.sh`, ~7 minutes for the HealthOmics run
itself (mostly ECR pull + container start).

## PBS → Nextflow translation

| PBS artifact | Nextflow equivalent | HealthOmics |
|---|---|---|
| `pbs/config/params.sh` | `params { }` in `nextflow/nextflow.config` | Run parameters JSON |
| `01_fastp.pbs` body | `process FASTP { script: ... }` | Task definition |
| `02_bwa_align.pbs` body | `process BWA_MEM2_ALIGN { ... }` | Task definition |
| `03_multiqc.pbs` body | `process MULTIQC { ... }` | Task definition |
| `#PBS -l select=1:ncpus=8:mem=16gb` | `cpus 8` / `memory '16 GB'` directives | `omics.c.2xlarge` instance |
| `module load fastp/1.3.3` | `container 'ECR_URI'` | Private ECR repo |
| `submit.sh` with `qsub -W depend=afterok:` | `workflow { FASTP \| BWA_MEM2_ALIGN \| MULTIQC }` | DAG inferred from channels |
| `data/samples/`, `data/reference/` | `Channel.fromPath`, `path` inputs | S3 URIs in run input JSON |
| `${OUTPUT_DIR}` | `publishDir` directive | S3 `outputUri` of the run |

## Container patterns explained

The three sub-folders under [`containers/`](containers/) demonstrate the
three real-world patterns side by side. Each has its own README with the
build commands, design rationale, and trade-offs.

| Pattern | Tool | Mechanism | Final image | Key learning |
|---|---|---|---|---|
| [**A — Mirror Docker Hub**](containers/fastp/) | `fastp` | `pull` → `tag` → `push` | ~134 MB | When a trusted public image already exists, mirror it; do not rebuild |
| [**B — Single-stage Dockerfile**](containers/multiqc/) | `multiqc` | `python:3.12-slim` + `pip install` | ~1.3 GB | Pure-Python tools rarely benefit from multi-stage; keep it simple |
| [**C — Multi-stage Dockerfile**](containers/bwa-mem2-samtools/) | `bwa-mem2 + samtools` | `debian:bookworm-slim` builder + slim runtime | ~105 MB | When you need compilation, separate builder from runtime to keep the image small |

## HealthOmics run results

End-to-end live run completed in **6 minutes 40 seconds** in `us-west-2`:

| Task | Instance | CPUs / Mem | Duration |
|---|---|---|---|
| FASTP (sample01) | `omics.c.xlarge` | 4 / 8 GB | 16 s |
| BWA_MEM2_ALIGN (sample01) | `omics.c.2xlarge` | 8 / 16 GB | 17 s |
| MULTIQC (sample01) | `omics.c.large` | 2 / 4 GB | 23 s |

`samtools flagstat` of the resulting BAM (preserved verbatim in
[`docs/images/sample01.flagstat.txt`](docs/images/sample01.flagstat.txt)):

```
4000 + 0 in total (QC-passed reads + QC-failed reads)
4000 + 0 primary
0 + 0 secondary
0 + 0 supplementary
0 + 0 duplicates
0 + 0 primary duplicates
4000 + 0 mapped (100.00% : N/A)
4000 + 0 primary mapped (100.00% : N/A)
4000 + 0 paired in sequencing
2000 + 0 read1
2000 + 0 read2
4000 + 0 properly paired (100.00% : N/A)
4000 + 0 with itself and mate mapped
0 + 0 singletons (0.00% : N/A)
0 + 0 with mate mapped to a different chr
0 + 0 with mate mapped to a different chr (mapQ>=5)
```

The MultiQC HTML report is regenerated by the workflow on every run; it is
not committed to git (~2.2 MB). After your own run, it lands at:

```
s3://<bucket>/<prefix>/outputs/<runId>/sample01/multiqc/sample01_multiqc.html
```

## Troubleshooting

The two failure modes most likely to hit you, plus a third
Nextflow-specific gotcha, are pre-documented in
[`docs/troubleshooting.md`](docs/troubleshooting.md):

1. `Unable to access image URI: ...` — ECR repo policy missing
2. `ECR image URI: <something>:local has an invalid structure` — bad
   container URI fallback
3. `Command 'ps' required by nextflow to collect task metrics cannot be found`
   — `procps` missing from a slim runtime image

## Cleanup

```bash
bash scripts/teardown.sh             # delete the HealthOmics workflow + run outputs
bash scripts/teardown.sh --full      # additionally delete IAM role + ECR repos
```

## Repository layout

```
.
├── pbs/                             ── BEFORE: 3-step PBS reference
│   ├── config/params.sh
│   ├── workflow/
│   │   ├── 01_fastp.pbs
│   │   ├── 02_bwa_align.pbs
│   │   ├── 03_multiqc.pbs
│   │   └── submit.sh
│   └── data/{samples,reference}/
│
├── nextflow/                        ── AFTER: Nextflow port
│   ├── main.nf
│   ├── nextflow.config
│   ├── parameter-template.json
│   └── modules/{fastp,bwa_mem2_align,multiqc}.nf
│
├── containers/                      ── Three container patterns
│   ├── fastp/                       Pattern A: mirror
│   ├── bwa-mem2-samtools/           Pattern C: multi-stage
│   └── multiqc/                     Pattern B: single-stage
│
├── aws/                             ── IAM / ECR / parameters templates
│   ├── trust-policy.json
│   ├── omics-execution-policy.json.template
│   ├── ecr-repo-policy.json
│   └── run-parameters.json.example
│
├── scripts/                         ── Single-purpose, idempotent
│   ├── make_test_data.py
│   ├── setup-aws.sh
│   ├── build-and-push.sh
│   ├── index-reference.sh
│   ├── upload-test-data.sh
│   ├── deploy-workflow.sh
│   ├── start-run.sh
│   ├── watch-run.sh
│   └── teardown.sh
│
├── test-data/                       ── Committed (~200 KB)
│   ├── reference/NC_001422.1.fasta  PhiX174 (5,386 bp)
│   └── samples/sample01_R{1,2}.fastq.gz   2000 simulated paired reads
│
├── docs/                            ── Supporting documentation
│   ├── architecture.md
│   ├── prerequisites.md
│   ├── troubleshooting.md
│   └── images/sample01.flagstat.txt   ← live HealthOmics run output
│
├── config.env.example
├── CONTRIBUTING.md
├── CODE_OF_CONDUCT.md
├── LICENSE
└── README.md
```

## License

This project is licensed under the **MIT No Attribution (MIT-0)** license.
See [LICENSE](LICENSE).
