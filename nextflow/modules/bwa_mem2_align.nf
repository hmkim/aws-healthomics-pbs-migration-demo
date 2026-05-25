/*
 * BWA_MEM2_ALIGN -- bwa-mem2 alignment + samtools sort/index/flagstat
 *
 * Equivalent PBS step: pbs/workflow/02_bwa_align.pbs
 *
 * The `reference` channel is the entire bundle of FASTA + bwa-mem2 indices
 * staged together by Nextflow into the task work directory.  We derive the
 * FASTA filename from `params.reference_fasta` in Groovy so the shell script
 * does not need any glob discovery (avoiding pipefail/errexit interactions).
 */
process BWA_MEM2_ALIGN {
    tag        "${sample_id}"
    label      'process_medium'
    publishDir "${params.outdir}/${sample_id}/aligned", mode: 'copy'

    input:
        tuple val(sample_id), path(r1), path(r2)
        path  reference

    output:
        tuple val(sample_id),
              path("${sample_id}.sorted.bam"),
              path("${sample_id}.sorted.bam.bai"), emit: bam
        path "${sample_id}.flagstat.txt",          emit: flagstat

    script:
    def fasta_name = file(params.reference_fasta).name
    """
    set -euo pipefail

    echo "--- staged files in \$PWD ---"
    ls -la
    echo "Using reference: ${fasta_name}"

    bwa-mem2 mem \\
        -t ${task.cpus} \\
        -R "@RG\\tID:${sample_id}\\tSM:${sample_id}\\tLB:${sample_id}\\tPL:ILLUMINA" \\
        ${fasta_name} ${r1} ${r2} \\
    | samtools sort -@ ${task.cpus} -o ${sample_id}.sorted.bam -

    samtools index ${sample_id}.sorted.bam
    samtools flagstat ${sample_id}.sorted.bam > ${sample_id}.flagstat.txt
    """
}
