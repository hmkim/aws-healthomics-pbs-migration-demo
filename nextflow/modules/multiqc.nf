/*
 * MULTIQC -- aggregate per-sample QC artifacts into a single HTML report
 *
 * Equivalent PBS step: pbs/workflow/03_multiqc.pbs
 *
 * Inputs are collected upstream in main.nf:
 *   - FASTP.out.report          (sample.fastp.json)
 *   - BWA_MEM2_ALIGN.out.flagstat (sample.flagstat.txt)
 *
 * MultiQC walks the staged work directory and auto-detects supported tools.
 */
process MULTIQC {
    tag        "${params.sample_id}"
    label      'process_low'
    publishDir "${params.outdir}/${params.sample_id}/multiqc", mode: 'copy'

    input:
        path '*'

    output:
        path "${params.sample_id}_multiqc.html"
        path "${params.sample_id}_multiqc_data"

    script:
    """
    set -euo pipefail
    multiqc -f -n ${params.sample_id}_multiqc .
    """
}
