Place paired-end FASTQ files here using the naming convention:

    <SAMPLE_ID>_R1.fastq.gz
    <SAMPLE_ID>_R2.fastq.gz

Example:
    sample01_R1.fastq.gz
    sample01_R2.fastq.gz

Override the sample ID at submission time:
    SAMPLE_ID=NA12878 ./workflow/submit.sh

For the demo, the small PhiX174 test data lives in ../../test-data/samples/.
