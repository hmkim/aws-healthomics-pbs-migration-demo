# Test reference: PhiX174 bacteriophage

## Provenance

- **Accession**: [`NC_001422.1`](https://www.ncbi.nlm.nih.gov/nuccore/NC_001422.1) — Enterobacteria phage phiX174 sensu lato, complete genome
- **Length**: 5,386 bp
- **Source**: NCBI E-utilities efetch
  ```
  https://eutils.ncbi.nlm.nih.gov/entrez/eutils/efetch.fcgi?db=nuccore&id=NC_001422.1&rettype=fasta&retmode=text
  ```
- **License**: Public domain (NCBI RefSeq)
- **Why PhiX174?** It is the universal Illumina sequencing spike-in control, so
  it is a real biological reference, well-known across the genomics community,
  and only ~5 kb — small enough to keep this demo's HealthOmics runtime under
  a couple of minutes per task.

## SHA256

The committed FASTA matches:

```
caa155c83967cc080f4f188f14f1f28c18d77448e87c3d00d3579ed348f4de2a  NC_001422.1.fasta
```

The matching `.sha256` file in this directory is verified by
`scripts/make_test_data.py` on every invocation; if NCBI ever serves a
re-formatted FASTA the script will warn and refresh the cache.

## Re-fetching

```bash
# From the repo root
python3 scripts/make_test_data.py --force-fetch
```

## bwa-mem2 / samtools indices

This directory only contains the FASTA. The `.0123 / .amb / .ann / .bwt.2bit.64
/ .pac / .fai` indices are generated on demand by `scripts/index-reference.sh`
(produced in Task 8) using the `bwa-mem2-samtools` container — that way the
index files stay out of git but are reproducible from the committed FASTA.
