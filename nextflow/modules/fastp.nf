/*
 * FASTP -- read QC + adapter trimming
 *
 * Equivalent PBS step: pbs/workflow/01_fastp.pbs
 */
process FASTP {
    tag        "${sample_id}"
    label      'process_low'
    publishDir "${params.outdir}/${sample_id}/trimmed", mode: 'copy'

    input:
        tuple val(sample_id), path(r1), path(r2)

    output:
        tuple val(sample_id),
              path("${sample_id}_R1.trimmed.fastq.gz"),
              path("${sample_id}_R2.trimmed.fastq.gz"), emit: trimmed
        path "${sample_id}.fastp.json",                  emit: report
        path "${sample_id}.fastp.html"

    script:
    """
    set -euo pipefail
    fastp \\
        -i ${r1} -I ${r2} \\
        -o ${sample_id}_R1.trimmed.fastq.gz \\
        -O ${sample_id}_R2.trimmed.fastq.gz \\
        --json ${sample_id}.fastp.json \\
        --html ${sample_id}.fastp.html \\
        --thread ${task.cpus}
    """
}
