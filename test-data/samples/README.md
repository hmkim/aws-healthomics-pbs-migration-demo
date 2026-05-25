# Test sample: simulated PhiX174 paired-end reads

`sample01_R1.fastq.gz` and `sample01_R2.fastq.gz` contain 2000 simulated
paired-end Illumina-style reads drawn from the PhiX174 reference in
`../reference/`.

## Simulation parameters (defaults, fully deterministic)

| Parameter | Value |
|---|---|
| Number of read pairs | 2000 |
| Read length | 100 bp |
| Insert size | mean 300 bp, sd 30 bp |
| Per-base substitution error rate | 0.5 % |
| Quality | phred 40 across every base (`I`) |
| Random seed | 42 |

The simulator (Python stdlib only) lives in `scripts/make_test_data.py`. With
the seed pinned and gzip mtime forced to zero, the output FASTQs are
byte-reproducible — the SHA256s of the committed files should match exactly
after `python3 scripts/make_test_data.py`.

## Regenerate

```bash
# From the repo root -- idempotent: skips fetching if the reference is
# already cached and matches the expected SHA256.
python3 scripts/make_test_data.py
```

## Override sample id / count

```bash
python3 scripts/make_test_data.py \
    --sample-id NA12878 \
    --n-pairs 5000 \
    --read-len 150 \
    --seed 1234
```
