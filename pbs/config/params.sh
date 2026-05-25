#!/usr/bin/env bash
# ---------------------------------------------------------------
# Workflow parameters (analogous to params { } in nextflow.config)
# ---------------------------------------------------------------
# Source this file from PBS scripts: `source ${PBS_O_WORKDIR}/../config/params.sh`
# Override on the command line:    `SAMPLE_ID=NA12878 ./submit.sh`
# ---------------------------------------------------------------

# --- Sample inputs --------------------------------------------------------
export SAMPLE_ID="${SAMPLE_ID:-sample01}"
export READS_R1="${READS_R1:-${PROJECT_DIR}/data/samples/${SAMPLE_ID}_R1.fastq.gz}"
export READS_R2="${READS_R2:-${PROJECT_DIR}/data/samples/${SAMPLE_ID}_R2.fastq.gz}"

# --- Reference ------------------------------------------------------------
# Expects bwa-mem2 indices alongside the FASTA (.0123 .amb .ann .bwt.2bit.64 .pac)
export REFERENCE_FASTA="${REFERENCE_FASTA:-${PROJECT_DIR}/data/reference/reference.fasta}"

# --- Outputs --------------------------------------------------------------
export OUTPUT_DIR="${OUTPUT_DIR:-${PROJECT_DIR}/results/${SAMPLE_ID}}"
export TRIMMED_DIR="${OUTPUT_DIR}/trimmed"
export ALIGNED_DIR="${OUTPUT_DIR}/aligned"
export MULTIQC_DIR="${OUTPUT_DIR}/multiqc"
export LOG_DIR="${OUTPUT_DIR}/logs"

# --- Tool versions / containers (used as-is by HealthOmics ECR mapping) ---
export FASTP_VERSION="1.3.3"
export BWA_MEM2_VERSION="2.2.1"
export SAMTOOLS_VERSION="1.23"
export MULTIQC_VERSION="1.35"

# --- Resources ------------------------------------------------------------
export THREADS_FASTP=4
export THREADS_BWA=8
export THREADS_MULTIQC=2
export MEM_FASTP="8gb"
export MEM_BWA="16gb"
export MEM_MULTIQC="4gb"
export WALLTIME_FASTP="01:00:00"
export WALLTIME_BWA="04:00:00"
export WALLTIME_MULTIQC="00:30:00"

mkdir -p "${TRIMMED_DIR}" "${ALIGNED_DIR}" "${MULTIQC_DIR}" "${LOG_DIR}"
