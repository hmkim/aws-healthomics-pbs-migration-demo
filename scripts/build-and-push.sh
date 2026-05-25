#!/usr/bin/env bash
# ---------------------------------------------------------------
# build-and-push.sh -- build (or mirror) the 3 container images and push
# them to private ECR.
#
# Usage:
#   bash scripts/build-and-push.sh fastp
#   bash scripts/build-and-push.sh bwa-mem2-samtools
#   bash scripts/build-and-push.sh multiqc
#   bash scripts/build-and-push.sh all
#
# After every successful push the resolved ECR URI is appended to
# containers/.images.env, which is sourced by Nextflow on local-docker
# runs.  The HealthOmics workflow already bakes the URIs into
# nextflow.config so it does not depend on this file.
# ---------------------------------------------------------------
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
# shellcheck source=./_lib.sh
source "${SCRIPT_DIR}/_lib.sh"

load_config
require_command aws docker

[[ $# -eq 1 ]] || die "usage: $0 {fastp|bwa-mem2-samtools|multiqc|all}"

target="$1"
images_env="${REPO_ROOT}/containers/.images.env"

ecr_login() {
    log "ECR login: $(registry)"
    aws_cli ecr get-login-password \
        | docker login --username AWS --password-stdin "$(registry)" >/dev/null
}

write_image_env() {
    # $1 = key (e.g. FASTP_IMAGE), $2 = full URI
    : >> "$images_env"   # ensure file exists
    grep -v "^${1}=" "$images_env" 2>/dev/null > "${images_env}.tmp" || true
    printf '%s=%s\n' "$1" "$2" >> "${images_env}.tmp"
    mv "${images_env}.tmp" "$images_env"
}

# -------- fastp: mirror staphb/fastp:$FASTP_VERSION ---------------------
mirror_fastp() {
    local src dst
    src="staphb/fastp:${FASTP_VERSION}"
    dst="$(image_uri fastp "${FASTP_VERSION}")"
    log "fastp: pulling $src and pushing to $dst"
    docker pull --platform linux/amd64 "$src"
    docker tag  "$src" "$dst"
    docker push "$dst"
    log "fastp: pushed $dst"
    write_image_env FASTP_IMAGE "$dst"
}

# -------- bwa-mem2-samtools: build multi-stage --------------------------
build_bwa() {
    local tag dst ctx
    tag="${BWA_MEM2_VERSION}_${SAMTOOLS_VERSION}"
    dst="$(image_uri bwa-mem2-samtools "$tag")"
    ctx="${REPO_ROOT}/containers/bwa-mem2-samtools"
    log "bwa-mem2-samtools: building $dst"
    docker build --platform linux/amd64 \
        --build-arg "BWA_MEM2_VERSION=${BWA_MEM2_VERSION}" \
        --build-arg "SAMTOOLS_VERSION=${SAMTOOLS_VERSION}" \
        -t "$dst" \
        "$ctx"
    docker push "$dst"
    log "bwa-mem2-samtools: pushed $dst"
    write_image_env BWA_IMAGE "$dst"
}

# -------- multiqc: build single-stage -----------------------------------
build_multiqc() {
    local dst ctx
    dst="$(image_uri multiqc "${MULTIQC_VERSION}")"
    ctx="${REPO_ROOT}/containers/multiqc"
    log "multiqc: building $dst"
    docker build --platform linux/amd64 \
        --build-arg "MULTIQC_VERSION=${MULTIQC_VERSION}" \
        -t "$dst" \
        "$ctx"
    docker push "$dst"
    log "multiqc: pushed $dst"
    write_image_env MULTIQC_IMAGE "$dst"
}

ecr_login

case "$target" in
    fastp)               mirror_fastp ;;
    bwa-mem2-samtools)   build_bwa ;;
    multiqc)             build_multiqc ;;
    all)                 mirror_fastp; build_bwa; build_multiqc ;;
    *)                   die "unknown target: $target" ;;
esac

cat <<EOF

============================================================
build-and-push.sh: complete

  Image URIs written to: ${images_env}
$(cat "$images_env" 2>/dev/null | sed 's/^/  /')
============================================================

Next:  bash scripts/index-reference.sh
       bash scripts/upload-test-data.sh
       bash scripts/deploy-workflow.sh
EOF
