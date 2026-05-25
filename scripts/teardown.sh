#!/usr/bin/env bash
# ---------------------------------------------------------------
# teardown.sh -- undo the AWS resources this demo creates.
#
# Default     : delete the HealthOmics workflow + its versions + run outputs.
# --full      : additionally delete the IAM role and the 3 ECR repos.
#
# Always interactive: prints what it will do and asks for confirmation
# before destructive calls.
# ---------------------------------------------------------------
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
# shellcheck source=./_lib.sh
source "${SCRIPT_DIR}/_lib.sh"

load_config
require_command aws

FULL=0
[[ "${1:-}" == "--full" ]] && FULL=1

confirm() {
    local prompt="$1"
    read -r -p "${prompt} [y/N] " ans
    [[ "$ans" == "y" || "$ans" == "Y" ]]
}

cat <<EOF
=============================================================
teardown.sh -- planned actions
  AWS profile     : ${AWS_PROFILE}
  Account / region: ${ACCOUNT_ID} / ${REGION}
  Workflow name   : ${WORKFLOW_NAME}
  S3 outputs      : s3://${BUCKET}/${BUCKET_PREFIX}/outputs/
EOF
if (( FULL )); then
    cat <<EOF
  IAM role        : ${ROLE_NAME}
  ECR repos       : ${ECR_PREFIX}/{fastp,bwa-mem2-samtools,multiqc}
EOF
fi
cat <<EOF

  Note: --full also deletes the IAM role and ECR repos
        (skip --full to preserve them for fast re-deploy)
=============================================================

EOF

confirm "Proceed?" || { log "aborted"; exit 0; }

# -------- Delete HealthOmics workflow + all versions --------------------
log "Looking up workflow ${WORKFLOW_NAME}..."
wf_id=$(aws_cli omics list-workflows \
    --query "items[?name=='${WORKFLOW_NAME}'].id | [0]" --output text)

if [[ "$wf_id" != "None" && -n "$wf_id" ]]; then
    log "Deleting versions of workflow ${wf_id}"
    aws_cli omics list-workflow-versions --workflow-id "$wf_id" \
            --query 'items[].versionName' --output text 2>/dev/null \
        | tr '\t' '\n' | grep -v '^$' \
        | while read -r v; do
            log "  delete version ${v}"
            aws_cli omics delete-workflow-version \
                    --workflow-id "$wf_id" --version-name "$v" 2>/dev/null || true
        done
    log "Deleting workflow ${wf_id}"
    aws_cli omics delete-workflow --id "$wf_id" || true
else
    log "  workflow not found (already deleted)"
fi

# -------- Delete S3 run outputs ----------------------------------------
log "Deleting S3 run outputs s3://${BUCKET}/${BUCKET_PREFIX}/outputs/"
aws_cli s3 rm "s3://${BUCKET}/${BUCKET_PREFIX}/outputs/" --recursive --only-show-errors

# -------- --full: also delete IAM role + ECR repos ---------------------
if (( FULL )); then
    log "Deleting IAM role ${ROLE_NAME}"
    aws_cli iam delete-role-policy --role-name "$ROLE_NAME" --policy-name OmicsExecutionPolicy 2>/dev/null || true
    aws_cli iam delete-role --role-name "$ROLE_NAME" 2>/dev/null || true

    for r in fastp bwa-mem2-samtools multiqc; do
        log "Deleting ECR repo ${ECR_PREFIX}/${r}"
        aws_cli ecr delete-repository --repository-name "${ECR_PREFIX}/${r}" --force 2>/dev/null || true
    done
fi

# -------- Local cleanup ------------------------------------------------
log "Cleaning local state files"
rm -f "${REPO_ROOT}/.deploy.env" "${REPO_ROOT}/.run.env" \
      "${REPO_ROOT}/workflow.zip" \
      "${REPO_ROOT}/aws/run-parameters.json" \
      "${REPO_ROOT}/aws/omics-execution-policy.json" \
      "${REPO_ROOT}/containers/.images.env"

log "teardown complete"
