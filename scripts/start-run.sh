#!/usr/bin/env bash
# ---------------------------------------------------------------
# start-run.sh -- launch a HealthOmics run of the deployed workflow.
#
# Reads WORKFLOW_ID/WORKFLOW_VERSION from .deploy.env (written by
# deploy-workflow.sh).  Renders run-parameters.json from the example
# template (substituting bucket / prefix), then calls omics start-run.
#
# Writes RUN_ID to .run.env for watch-run.sh.
# ---------------------------------------------------------------
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
# shellcheck source=./_lib.sh
source "${SCRIPT_DIR}/_lib.sh"

load_config
require_command aws

deploy_env="${REPO_ROOT}/.deploy.env"
[[ -f "$deploy_env" ]] || die "${deploy_env} not found; run scripts/deploy-workflow.sh first"
# shellcheck disable=SC1090
source "$deploy_env"
[[ -n "${WORKFLOW_ID:-}" ]] || die "WORKFLOW_ID missing from $deploy_env"

# ---- render run parameters --------------------------------------------
template="${REPO_ROOT}/aws/run-parameters.json.example"
rendered="${REPO_ROOT}/aws/run-parameters.json"
[[ -f "$template" ]] || die "missing $template"

# Resolve the 3 ECR image URIs from containers/.images.env (written by
# build-and-push.sh).  Required for HealthOmics, optional for local runs.
images_env="${REPO_ROOT}/containers/.images.env"
[[ -f "$images_env" ]] || die "${images_env} missing; run scripts/build-and-push.sh all first"
# shellcheck disable=SC1090
source "$images_env"
for v in FASTP_IMAGE BWA_IMAGE MULTIQC_IMAGE; do
    [[ -n "${!v:-}" ]] || die "$v missing from $images_env"
done

sed -e "s|\${BUCKET}|${BUCKET}|g" \
    -e "s|\${BUCKET_PREFIX}|${BUCKET_PREFIX}|g" \
    -e "s|\${FASTP_IMAGE}|${FASTP_IMAGE}|g" \
    -e "s|\${BWA_IMAGE}|${BWA_IMAGE}|g" \
    -e "s|\${MULTIQC_IMAGE}|${MULTIQC_IMAGE}|g" \
    "$template" > "$rendered"
log "Rendered run parameters -> ${rendered}"
sed 's/^/  /' "$rendered"

# ---- start the run -----------------------------------------------------
ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/${ROLE_NAME}"
RUN_NAME="demo-$(date +%Y%m%d-%H%M%S)"

start_args=(
    --workflow-id "$WORKFLOW_ID"
    --workflow-type PRIVATE
    --role-arn "$ROLE_ARN"
    --output-uri "s3://${BUCKET}/${BUCKET_PREFIX}/outputs/"
    --storage-type DYNAMIC
    --parameters "file://${rendered}"
    --name "$RUN_NAME"
    --tags demo=pbs-to-healthomics
)
if [[ -n "${WORKFLOW_VERSION:-}" ]]; then
    start_args+=( --workflow-version-name "$WORKFLOW_VERSION" )
fi

log "Starting run: ${RUN_NAME}  (workflow ${WORKFLOW_ID}${WORKFLOW_VERSION:+ ${WORKFLOW_VERSION}})"
out=$(aws_cli omics start-run "${start_args[@]}")
RUN_ID=$(echo "$out" | python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])')

run_env="${REPO_ROOT}/.run.env"
{
    printf 'RUN_ID=%s\n'   "$RUN_ID"
    printf 'RUN_NAME=%s\n' "$RUN_NAME"
} > "$run_env"

cat <<EOF

============================================================
start-run.sh: complete

  Run ID    : ${RUN_ID}
  Run name  : ${RUN_NAME}
  Output URI: s3://${BUCKET}/${BUCKET_PREFIX}/outputs/${RUN_ID}/
  Wrote     : ${run_env}
============================================================

Next:  bash scripts/watch-run.sh
EOF
