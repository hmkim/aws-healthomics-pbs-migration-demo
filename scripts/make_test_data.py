#!/usr/bin/env python3
"""
make_test_data.py -- generate small, deterministic test data for the demo.

Steps:
  1. Fetch the PhiX174 reference (NCBI nuccore NC_001422.1, 5,386 bp) once
     and cache it under test-data/reference/.  Skips re-download if the file
     already exists with the expected SHA256.
  2. Simulate `--n-pairs` paired-end reads (default 2000, 100 bp) drawn at
     uniformly random positions on the reference, with a small per-base
     substitution error rate (default 0.5 percent).  Deterministic given a
     seed.

Outputs:
  test-data/reference/NC_001422.1.fasta
  test-data/reference/NC_001422.1.fasta.sha256
  test-data/samples/sample01_R1.fastq.gz
  test-data/samples/sample01_R2.fastq.gz

Uses only the Python standard library (urllib, gzip, hashlib, random).
"""
from __future__ import annotations

import argparse
import gzip
import hashlib
import random
import sys
import urllib.request
from pathlib import Path

# Reference sequence (NCBI nuccore record; PhiX174 bacteriophage).
ACCESSION = "NC_001422.1"
EFETCH_URL = (
    "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/efetch.fcgi"
    f"?db=nuccore&id={ACCESSION}&rettype=fasta&retmode=text"
)

# PhiX174 RefSeq record SHA256 (FASTA, LF line endings).  Used for
# integrity checking; if NCBI ever serves a re-formatted version, the
# script will report the discrepancy and re-fetch can be skipped with
# --skip-fetch-check.
EXPECTED_REFERENCE_SHA256 = (
    "caa155c83967cc080f4f188f14f1f28c18d77448e87c3d00d3579ed348f4de2a"
)

ALPHABET = "ACGT"
COMPLEMENT = str.maketrans("ACGTNacgtn", "TGCANtgcan")

DEFAULT_N_PAIRS = 2000
DEFAULT_READ_LEN = 100
DEFAULT_SEED = 42
DEFAULT_INSERT_MEAN = 300
DEFAULT_INSERT_SD = 30
DEFAULT_ERROR_RATE = 0.005
DEFAULT_SAMPLE_ID = "sample01"


# ----- helpers --------------------------------------------------------------


def revcomp(seq: str) -> str:
    return seq.translate(COMPLEMENT)[::-1]


def mutate(seq: str, rng: random.Random, rate: float) -> str:
    if rate <= 0:
        return seq
    out = []
    for base in seq:
        if rng.random() < rate:
            out.append(rng.choice([b for b in ALPHABET if b != base]))
        else:
            out.append(base)
    return "".join(out)


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 16), b""):
            h.update(chunk)
    return h.hexdigest()


def fetch_reference(out_fasta: Path, *, force: bool = False) -> str:
    """Fetch the PhiX174 FASTA from NCBI E-utilities.

    Returns the on-disk SHA256.
    """
    out_fasta.parent.mkdir(parents=True, exist_ok=True)

    if out_fasta.exists() and not force:
        digest = sha256_file(out_fasta)
        if digest == EXPECTED_REFERENCE_SHA256:
            print(f"[fetch] {out_fasta} already present and SHA256 matches -- skipping",
                  file=sys.stderr)
            return digest
        print(
            f"[fetch] {out_fasta} exists but SHA256 differs "
            f"(have {digest[:12]}, expected {EXPECTED_REFERENCE_SHA256[:12]}); re-fetching",
            file=sys.stderr,
        )

    print(f"[fetch] downloading {ACCESSION} from NCBI E-utilities", file=sys.stderr)
    req = urllib.request.Request(
        EFETCH_URL,
        headers={"User-Agent": "aws-healthomics-pbs-migration-demo/0.1"},
    )
    with urllib.request.urlopen(req, timeout=60) as resp:
        data = resp.read()
    # Normalise line endings so the SHA256 is platform-independent.
    text = data.decode("utf-8").replace("\r\n", "\n").replace("\r", "\n")
    out_fasta.write_text(text)
    digest = sha256_file(out_fasta)
    print(f"[fetch] wrote {out_fasta} ({len(text):,} bytes, sha256={digest[:12]}...)",
          file=sys.stderr)
    return digest


def parse_fasta(path: Path) -> tuple[str, str]:
    """Return (header_first_token, sequence) for a single-record FASTA."""
    name = ""
    seq_chunks: list[str] = []
    with path.open() as fh:
        for line in fh:
            line = line.rstrip("\n").rstrip("\r")
            if not line:
                continue
            if line.startswith(">"):
                if name:
                    raise RuntimeError(f"{path}: more than one record; expected single contig")
                name = line[1:].split()[0]
            else:
                seq_chunks.append(line.upper())
    if not name:
        raise RuntimeError(f"{path}: no FASTA record found")
    seq = "".join(seq_chunks)
    if any(b not in "ACGTN" for b in seq):
        raise RuntimeError(f"{path}: unexpected base in sequence")
    return name, seq


def write_fastq_gz(path: Path, records: list[tuple[str, str]]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    # mtime=0 + filename="" makes the gzip output byte-reproducible across
    # invocations -- crucial for committing the test data with a stable hash.
    with open(path, "wb") as raw, gzip.GzipFile(
        filename="", mode="wb", fileobj=raw, mtime=0
    ) as gz:
        for read_id, seq in records:
            qual = "I" * len(seq)  # phred 40 across the board
            gz.write(f"@{read_id}\n{seq}\n+\n{qual}\n".encode("ascii"))


def simulate_pairs(
    reference: str,
    *,
    sample_id: str,
    n_pairs: int,
    read_len: int,
    seed: int,
    error_rate: float,
    insert_mean: int,
    insert_sd: int,
) -> tuple[list[tuple[str, str]], list[tuple[str, str]]]:
    rng = random.Random(seed)
    ref_len = len(reference)

    if read_len * 2 + 50 > ref_len:
        raise RuntimeError(
            f"read_len*2 + 50 ({read_len*2+50}) > reference length ({ref_len})"
        )

    r1: list[tuple[str, str]] = []
    r2: list[tuple[str, str]] = []
    for i in range(n_pairs):
        insert = max(read_len + 20, int(rng.gauss(insert_mean, insert_sd)))
        max_start = ref_len - insert
        if max_start <= 0:
            insert = read_len + 50
            max_start = ref_len - insert
        start = rng.randint(0, max_start)
        fragment = reference[start : start + insert]

        r1_seq = mutate(fragment[:read_len], rng, error_rate)
        r2_seq = mutate(revcomp(fragment[-read_len:]), rng, error_rate)

        rid = f"{sample_id}_read_{i:05d}"
        r1.append((f"{rid}/1", r1_seq))
        r2.append((f"{rid}/2", r2_seq))

    return r1, r2


# ----- entrypoint -----------------------------------------------------------


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[1])
    parser.add_argument(
        "--output-dir", type=Path, default=Path("test-data"),
        help="root output directory (default: test-data)",
    )
    parser.add_argument(
        "--sample-id", default=DEFAULT_SAMPLE_ID,
        help="sample identifier used in output filenames (default: sample01)",
    )
    parser.add_argument(
        "--n-pairs", type=int, default=DEFAULT_N_PAIRS,
        help=f"number of read pairs to simulate (default: {DEFAULT_N_PAIRS})",
    )
    parser.add_argument(
        "--read-len", type=int, default=DEFAULT_READ_LEN,
        help=f"read length in bp (default: {DEFAULT_READ_LEN})",
    )
    parser.add_argument(
        "--seed", type=int, default=DEFAULT_SEED,
        help=f"random seed (default: {DEFAULT_SEED})",
    )
    parser.add_argument(
        "--error-rate", type=float, default=DEFAULT_ERROR_RATE,
        help=f"per-base substitution error rate (default: {DEFAULT_ERROR_RATE})",
    )
    parser.add_argument(
        "--insert-mean", type=int, default=DEFAULT_INSERT_MEAN,
        help="mean insert size (default: 300)",
    )
    parser.add_argument(
        "--insert-sd", type=int, default=DEFAULT_INSERT_SD,
        help="insert size standard deviation (default: 30)",
    )
    parser.add_argument(
        "--force-fetch", action="store_true",
        help="re-download the reference even if it is already cached",
    )
    parser.add_argument(
        "--skip-fetch-check", action="store_true",
        help="skip the expected-SHA256 comparison after fetching",
    )
    args = parser.parse_args()

    ref_dir = args.output_dir / "reference"
    samples_dir = args.output_dir / "samples"
    fasta_path = ref_dir / f"{ACCESSION}.fasta"
    sha_path = ref_dir / f"{ACCESSION}.fasta.sha256"

    digest = fetch_reference(fasta_path, force=args.force_fetch)
    sha_path.write_text(f"{digest}  {fasta_path.name}\n")

    if not args.skip_fetch_check and digest != EXPECTED_REFERENCE_SHA256:
        print(
            f"[fetch] WARNING: reference SHA256 differs from pinned value\n"
            f"  got      : {digest}\n"
            f"  expected : {EXPECTED_REFERENCE_SHA256}",
            file=sys.stderr,
        )

    name, ref_seq = parse_fasta(fasta_path)
    print(f"[ref] loaded {name} ({len(ref_seq):,} bp)", file=sys.stderr)

    r1, r2 = simulate_pairs(
        ref_seq,
        sample_id=args.sample_id,
        n_pairs=args.n_pairs,
        read_len=args.read_len,
        seed=args.seed,
        error_rate=args.error_rate,
        insert_mean=args.insert_mean,
        insert_sd=args.insert_sd,
    )

    r1_path = samples_dir / f"{args.sample_id}_R1.fastq.gz"
    r2_path = samples_dir / f"{args.sample_id}_R2.fastq.gz"
    write_fastq_gz(r1_path, r1)
    write_fastq_gz(r2_path, r2)
    print(f"[sim] wrote {r1_path} and {r2_path} ({args.n_pairs} pairs)",
          file=sys.stderr)

    # Sanity-check FASTQ structure.
    for fq in (r1_path, r2_path):
        with gzip.open(fq, "rt") as fh:
            n = sum(1 for _ in fh)
        if n % 4 != 0:
            raise RuntimeError(f"{fq}: line count {n} not divisible by 4")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
