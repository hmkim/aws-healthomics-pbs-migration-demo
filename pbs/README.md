# PBS Reference Implementation (BEFORE)

This is the pre-migration baseline: a three-step genomics pipeline expressed as
classic PBS job scripts with `qsub -W depend=afterok:` dependency chaining.

```
   paired FASTQ
        │
        ▼
 ┌──────────────┐
 │ 01_fastp.pbs │   QC + adapter trimming  (fastp)
 └──────┬───────┘
        │ trimmed FASTQ + fastp.json
        ▼
 ┌──────────────────┐
 │ 02_bwa_align.pbs │   bwa-mem2 + samtools sort / index / flagstat
 └──────┬───────────┘
        │ sorted BAM + flagstat.txt
        ▼
 ┌────────────────┐
 │ 03_multiqc.pbs │   aggregate fastp.json + flagstat.txt
 └──────┬─────────┘
        │
        ▼
   MultiQC HTML report
```

The Nextflow port lives in [`../nextflow/`](../nextflow/). Each `.pbs` file
embeds its equivalent Nextflow `process { }` block as a header comment so the
translation is line-by-line obvious.

## Layout

```
pbs/
├── config/
│   └── params.sh                # ≈ params { } in nextflow.config
├── workflow/
│   ├── 01_fastp.pbs             # ≈ process FASTP
│   ├── 02_bwa_align.pbs         # ≈ process BWA_MEM2_ALIGN
│   ├── 03_multiqc.pbs           # ≈ process MULTIQC
│   └── submit.sh                # ≈ workflow { ... } -- qsub chain
└── data/
    ├── samples/                 # paired FASTQ goes here
    └── reference/               # FASTA + bwa-mem2 indices go here
```

## Run on a real PBS cluster

```bash
# Build the bwa-mem2 index ONCE for the reference
bwa-mem2 index data/reference/reference.fasta
samtools faidx  data/reference/reference.fasta

# Submit the three-job chain
chmod +x workflow/submit.sh
./workflow/submit.sh           # defaults to SAMPLE_ID=sample01

# Override
SAMPLE_ID=NA12878 \
  READS_R1=/path/NA12878_R1.fastq.gz \
  READS_R2=/path/NA12878_R2.fastq.gz \
  REFERENCE_FASTA=/path/GRCh38.fasta \
  ./workflow/submit.sh
```

Output prints the three job IDs and the dependency chain:

```
Submitted Step 1 (fastp)             : 12345.pbs
Submitted Step 2 (bwa_mem2_align)    : 12346.pbs   (after 12345.pbs)
Submitted Step 3 (multiqc)           : 12347.pbs   (after 12346.pbs)
Dependency chain : 12345.pbs -> 12346.pbs -> 12347.pbs
```

## Outputs

```
results/sample01/
├── trimmed/      sample01_R{1,2}.trimmed.fastq.gz   sample01.fastp.{json,html}
├── aligned/      sample01.sorted.bam{,.bai}         sample01.flagstat.txt
├── multiqc/      sample01_multiqc.html              sample01_multiqc_data/
└── logs/         *.log
```

## How this maps to Nextflow / HealthOmics

See the top-level [README.md](../README.md) for the full mapping table. The
short version: each `.pbs` body becomes a Nextflow `process` body, each
`module load` becomes a `container 'ECR_URI'`, and the whole `submit.sh`
dependency graph becomes the Nextflow `workflow { }` block.
