#!/usr/bin/env bash
# ---------------------------------------------------------------
# scripts/_lib.sh -- shared helpers for the orchestration scripts.
#
# Sourced by every scripts/*.sh.  Provides:
#   - load_config       : sources config.env, validates required vars
#   - aws_cli           : `aws` with $AWS_PROFILE pre-applied
#   - log / die         : stderr-friendly logging
#   - registry / image_uri : ECR helpers
# ---------------------------------------------------------------

set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." &>/dev/null && pwd)"
export REPO_ROOT

log() { printf '\033[1;34m[%s]\033[0m %s\n' "$(date +%H:%M:%S)" "$*" >&2; }
warn() { printf '\033[1;33m[%s WARN]\033[0m %s\n' "$(date +%H:%M:%S)" "$*" >&2; }
die() { printf '\033[1;31m[%s ERR ]\033[0m %s\n' "$(date +%H:%M:%S)" "$*" >&2; exit 1; }

load_config() {
    local cfg="${REPO_ROOT}/config.env"
    [[ -f "$cfg" ]] || die "config.env not found. Run: cp config.env.example config.env && \$EDITOR config.env"
    # shellcheck disable=SC1090
    source "$cfg"

    local missing=()
    for v in AWS_PROFILE ACCOUNT_ID REGION BUCKET BUCKET_PREFIX ROLE_NAME ECR_PREFIX WORKFLOW_NAME \
             FASTP_VERSION BWA_MEM2_VERSION SAMTOOLS_VERSION MULTIQC_VERSION; do
        [[ -n "${!v:-}" ]] || missing+=("$v")
    done
    if (( ${#missing[@]} )); then
        die "config.env is missing: ${missing[*]}"
    fi

    export AWS_PROFILE ACCOUNT_ID REGION BUCKET BUCKET_PREFIX ROLE_NAME ECR_PREFIX WORKFLOW_NAME
    export FASTP_VERSION BWA_MEM2_VERSION SAMTOOLS_VERSION MULTIQC_VERSION
}

aws_cli() {
    aws --profile "$AWS_PROFILE" --region "$REGION" "$@"
}

registry() {
    printf '%s.dkr.ecr.%s.amazonaws.com' "$ACCOUNT_ID" "$REGION"
}

image_uri() {
    # $1 = repo basename (fastp / bwa-mem2-samtools / multiqc), $2 = tag
    printf '%s/%s/%s:%s' "$(registry)" "$ECR_PREFIX" "$1" "$2"
}

require_command() {
    for cmd in "$@"; do
        command -v "$cmd" >/dev/null 2>&1 || die "required command not on PATH: $cmd"
    done
}
