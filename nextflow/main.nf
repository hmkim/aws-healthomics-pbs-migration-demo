/*
 * Three-step genomics workflow for AWS HealthOmics
 *
 *   FASTP  ->  BWA_MEM2_ALIGN  ->  MULTIQC
 *
 * Mirrors the PBS reference implementation in ../pbs/.
 */
nextflow.enable.dsl = 2

include { FASTP          } from './modules/fastp.nf'
include { BWA_MEM2_ALIGN } from './modules/bwa_mem2_align.nf'
include { MULTIQC        } from './modules/multiqc.nf'

workflow {

    // ---- Inputs ---------------------------------------------------------
    reads_ch = Channel.of(
        tuple(params.sample_id, file(params.reads_r1), file(params.reads_r2))
    )

    // bwa-mem2 needs the FASTA + every index file staged together.  Collect
    // the entire prefix glob into a single value channel so each task gets
    // the full bundle.
    reference_ch = Channel
        .fromPath(params.reference_fasta + '*')
        .collect()

    // ---- DAG ------------------------------------------------------------
    FASTP(reads_ch)
    BWA_MEM2_ALIGN(FASTP.out.trimmed, reference_ch)
    MULTIQC(
        FASTP.out.report
            .mix(BWA_MEM2_ALIGN.out.flagstat)
            .collect()
    )
}
