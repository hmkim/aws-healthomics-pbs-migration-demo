#!/usr/bin/env bash
# ---------------------------------------------------------------
# deploy-workflow.sh -- package the nextflow/ directory and register
# the resulting zip with HealthOmics as a private workflow (or as a new
# version if a workflow with $WORKFLOW_NAME already exists).
#
# Polls until the workflow / version reaches ACTIVE (or fails fast).
# Writes WORKFLOW_ID and WORKFLOW_VERSION to .deploy.env for the
# downstream start-run.sh.
# ---------------------------------------------------------------
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
# shellcheck source=./_lib.sh
source "${SCRIPT_DIR}/_lib.sh"

load_config
require_command aws zip

ZIP="${REPO_ROOT}/workflow.zip"
PARAM_TEMPLATE="${REPO_ROOT}/nextflow/parameter-template.json"
[[ -f "$PARAM_TEMPLATE" ]] || die "missing $PARAM_TEMPLATE"

# -------- package -------------------------------------------------------
log "Packaging nextflow/ -> ${ZIP}"
rm -f "$ZIP"
( cd "${REPO_ROOT}/nextflow" && zip -qr "$ZIP" main.nf nextflow.config modules/ )
log "  $(unzip -l "$ZIP" | tail -1 | xargs)"

# -------- find existing workflow ---------------------------------------
log "Looking up workflow named: ${WORKFLOW_NAME}"
existing_id=$(aws_cli omics list-workflows \
    --query "items[?name=='${WORKFLOW_NAME}'].id | [0]" --output text)

new_version() {
    # increment vN where N is highest existing numeric suffix; default v1
    local highest
    highest=$(aws_cli omics list-workflow-versions --workflow-id "$1" \
        --query 'items[].versionName' --output json \
        | python3 -c '
import json,sys,re
nums=[int(m.group(1)) for v in json.load(sys.stdin) if (m:=re.match(r"v(\d+)$",v))]
print(max(nums) if nums else 0)
')
    printf 'v%d' "$((highest + 1))"
}

if [[ "$existing_id" == "None" || -z "$existing_id" ]]; then
    log "Creating NEW workflow"
    create_out=$(aws_cli omics create-workflow \
        --name "$WORKFLOW_NAME" \
        --description "PBS to HealthOmics migration demo: FASTP -> BWA_MEM2_ALIGN -> MULTIQC" \
        --engine NEXTFLOW \
        --main main.nf \
        --definition-zip "fileb://${ZIP}" \
        --parameter-template "file://${PARAM_TEMPLATE}" \
        --tags demo=pbs-to-healthomics)
    workflow_id=$(echo "$create_out" | python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])')
    workflow_version=""
    log "  workflow id: ${workflow_id} (default version)"
else
    workflow_id="$existing_id"
    workflow_version=$(new_version "$workflow_id")
    log "Workflow exists (id ${workflow_id}); creating version ${workflow_version}"
    aws_cli omics create-workflow-version \
        --workflow-id "$workflow_id" \
        --version-name "$workflow_version" \
        --description "Re-deploy from $(git -C "$REPO_ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)" \
        --engine NEXTFLOW \
        --main main.nf \
        --definition-zip "fileb://${ZIP}" \
        --parameter-template "file://${PARAM_TEMPLATE}" >/dev/null
fi

# -------- poll until ACTIVE --------------------------------------------
log "Polling for ACTIVE..."
deadline=$(( $(date +%s) + 300 ))
while :; do
    if [[ -n "$workflow_version" ]]; then
        status=$(aws_cli omics get-workflow-version \
            --workflow-id "$workflow_id" --version-name "$workflow_version" \
            --query 'status' --output text)
    else
        status=$(aws_cli omics get-workflow --id "$workflow_id" --query 'status' --output text)
    fi
    log "  status=$status"
    case "$status" in
        ACTIVE) break ;;
        FAILED|DELETED) die "workflow registration failed: $status" ;;
    esac
    [[ $(date +%s) -lt $deadline ]] || die "TIMEOUT waiting for ACTIVE"
    sleep 5
done

# -------- persist for downstream scripts -------------------------------
deploy_env="${REPO_ROOT}/.deploy.env"
{
    printf 'WORKFLOW_ID=%s\n'      "$workflow_id"
    printf 'WORKFLOW_VERSION=%s\n' "${workflow_version:-}"
} > "$deploy_env"

cat <<EOF

============================================================
deploy-workflow.sh: complete

  Workflow ID      : ${workflow_id}
  Workflow version : ${workflow_version:-(default)}
  Wrote            : ${deploy_env}
============================================================

Next:  bash scripts/start-run.sh && bash scripts/watch-run.sh
EOF
