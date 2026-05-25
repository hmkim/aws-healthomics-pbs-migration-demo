#!/usr/bin/env bash
# ---------------------------------------------------------------
# submit.sh -- workflow driver
#
# Submits the three-step pipeline to PBS with dependency edges so each
# step only runs after the previous one finishes successfully:
#
#       [01_fastp]  --afterok-->  [02_bwa_mem2_align]  --afterok-->  [03_multiqc]
#
# This is the PBS equivalent of a Nextflow `workflow { }` block:
#
#   workflow {
#       reads = Channel.of( tuple(params.sample_id, file(params.reads_r1), file(params.reads_r2)) )
#       ref   = Channel.fromPath(params.reference_fasta + '*').collect()
#       FASTP(reads)
#       BWA_MEM2_ALIGN(FASTP.out.trimmed, ref)
#       MULTIQC( FASTP.out.report.mix(BWA_MEM2_ALIGN.out.flagstat).collect() )
#   }
# ---------------------------------------------------------------
set -euo pipefail

# Resolve project directory (parent of this script's folder)
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
export PROJECT_DIR="$(cd -- "${SCRIPT_DIR}/.." &>/dev/null && pwd)"

# Load params so we can echo a summary before submitting
source "${PROJECT_DIR}/config/params.sh"

cat <<EOF
=============================================================
Submitting three-step genomics workflow
  Sample        : ${SAMPLE_ID}
  R1            : ${READS_R1}
  R2            : ${READS_R2}
  Reference     : ${REFERENCE_FASTA}
  Output dir    : ${OUTPUT_DIR}
=============================================================
EOF

# Common qsub args -- export PROJECT_DIR & SAMPLE_ID into the job env
COMMON_VARS="PROJECT_DIR=${PROJECT_DIR},SAMPLE_ID=${SAMPLE_ID}"

# --- Step 1: fastp ------------------------------------------------------
JOB1=$(qsub \
    -N "fastp_${SAMPLE_ID}" \
    -o "${LOG_DIR}/fastp.${SAMPLE_ID}.pbs.log" \
    -v "${COMMON_VARS}" \
    "${SCRIPT_DIR}/01_fastp.pbs")
echo "Submitted Step 1 (fastp)             : ${JOB1}"

# --- Step 2: bwa-mem2  (depends on Step 1 success) ----------------------
JOB2=$(qsub \
    -N "bwa_${SAMPLE_ID}" \
    -o "${LOG_DIR}/bwa.${SAMPLE_ID}.pbs.log" \
    -W "depend=afterok:${JOB1}" \
    -v "${COMMON_VARS}" \
    "${SCRIPT_DIR}/02_bwa_align.pbs")
echo "Submitted Step 2 (bwa_mem2_align)    : ${JOB2}   (after ${JOB1})"

# --- Step 3: multiqc   (depends on Step 2 success) ----------------------
JOB3=$(qsub \
    -N "mqc_${SAMPLE_ID}" \
    -o "${LOG_DIR}/multiqc.${SAMPLE_ID}.pbs.log" \
    -W "depend=afterok:${JOB2}" \
    -v "${COMMON_VARS}" \
    "${SCRIPT_DIR}/03_multiqc.pbs")
echo "Submitted Step 3 (multiqc)           : ${JOB3}   (after ${JOB2})"

cat <<EOF

Dependency chain : ${JOB1} -> ${JOB2} -> ${JOB3}
Track with       : qstat -t ${JOB1} ${JOB2} ${JOB3}
Logs             : ${LOG_DIR}
EOF
