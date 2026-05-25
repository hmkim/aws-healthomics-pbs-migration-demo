#!/usr/bin/env bash
# ---------------------------------------------------------------
# upload-test-data.sh -- copy the local test-data/ tree to S3 under
# s3://$BUCKET/$BUCKET_PREFIX/inputs/
#
# Runs index-reference.sh first to ensure the bwa-mem2 indices exist
# (they are gitignored and regenerated on demand).
# ---------------------------------------------------------------
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
# shellcheck source=./_lib.sh
source "${SCRIPT_DIR}/_lib.sh"

load_config
require_command aws

# Make sure indices exist
bash "${SCRIPT_DIR}/index-reference.sh"

LOCAL_REF="${REPO_ROOT}/test-data/reference"
LOCAL_SAMPLES="${REPO_ROOT}/test-data/samples"
S3_REF="s3://${BUCKET}/${BUCKET_PREFIX}/inputs/reference/"
S3_SAMPLES="s3://${BUCKET}/${BUCKET_PREFIX}/inputs/samples/"

log "Syncing reference -> ${S3_REF}"
aws_cli s3 sync "$LOCAL_REF" "$S3_REF" \
    --exclude "README*" --exclude ".gitkeep"

log "Syncing samples   -> ${S3_SAMPLES}"
aws_cli s3 sync "$LOCAL_SAMPLES" "$S3_SAMPLES" \
    --exclude "README*" --exclude ".gitkeep"

log "Final S3 layout:"
aws_cli s3 ls --recursive "s3://${BUCKET}/${BUCKET_PREFIX}/inputs/" | sed 's/^/  /'
