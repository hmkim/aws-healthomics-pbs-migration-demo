Place the reference FASTA and its bwa-mem2 + samtools indices here:

    reference.fasta
    reference.fasta.fai          (samtools faidx)
    reference.fasta.0123         \
    reference.fasta.amb           \
    reference.fasta.ann            \  bwa-mem2 index
    reference.fasta.bwt.2bit.64   /
    reference.fasta.pac          /

Build the indices once:
    bwa-mem2 index reference.fasta
    samtools faidx  reference.fasta

For the demo, the small PhiX174 reference lives in ../../test-data/reference/.
