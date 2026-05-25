#!/usr/bin/env bash
# ---------------------------------------------------------------
# index-reference.sh -- build bwa-mem2 + samtools indices for the local
# test-data/reference/NC_001422.1.fasta using the bwa-mem2-samtools
# container we just pushed to ECR (or its local tag).
#
# Idempotent: skips if all index files already exist.
# ---------------------------------------------------------------
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
# shellcheck source=./_lib.sh
source "${SCRIPT_DIR}/_lib.sh"

load_config
require_command docker

REF="${REPO_ROOT}/test-data/reference/NC_001422.1.fasta"
[[ -f "$REF" ]] || die "test reference not found at $REF; run: python3 scripts/make_test_data.py"

# bwa-mem2 produces these alongside the FASTA
NEEDED=(
    "${REF}.0123"
    "${REF}.amb"
    "${REF}.ann"
    "${REF}.bwt.2bit.64"
    "${REF}.pac"
    "${REF}.fai"
)

missing=0
for f in "${NEEDED[@]}"; do
    [[ -f "$f" ]] || missing=1
done
if (( missing == 0 )); then
    log "All bwa-mem2 + samtools index files already present -- nothing to do"
    exit 0
fi

# Prefer the local image (faster / no AWS creds needed); fall back to ECR.
img_local="bwa-mem2-samtools:local"
img_ecr="$(image_uri bwa-mem2-samtools "${BWA_MEM2_VERSION}_${SAMTOOLS_VERSION}")"

if docker image inspect "$img_local" >/dev/null 2>&1; then
    img="$img_local"
elif docker image inspect "$img_ecr" >/dev/null 2>&1; then
    img="$img_ecr"
else
    log "no cached image; pulling $img_ecr from ECR"
    aws_cli ecr get-login-password \
        | docker login --username AWS --password-stdin "$(registry)" >/dev/null
    docker pull --platform linux/amd64 "$img_ecr"
    img="$img_ecr"
fi

log "Indexing $REF using $img"
docker run --rm --platform linux/amd64 \
    -v "${REPO_ROOT}/test-data/reference:/work" \
    -u "$(id -u):$(id -g)" \
    "$img" \
    bash -c '
        set -euo pipefail
        cd /work
        bwa-mem2 index NC_001422.1.fasta
        samtools faidx  NC_001422.1.fasta
        ls -la NC_001422.1.fasta*
    '

log "Indices written to test-data/reference/"
