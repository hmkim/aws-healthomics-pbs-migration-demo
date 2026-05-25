#!/usr/bin/env bash
# ---------------------------------------------------------------
# watch-run.sh -- poll a HealthOmics run to terminal state and print a
# summary on completion (or dump CloudWatch logs of the failing task on
# failure).
#
# Reads RUN_ID from .run.env (written by start-run.sh).
# ---------------------------------------------------------------
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
# shellcheck source=./_lib.sh
source "${SCRIPT_DIR}/_lib.sh"

load_config
require_command aws

run_env="${REPO_ROOT}/.run.env"
[[ -f "$run_env" ]] || die "${run_env} not found; run scripts/start-run.sh first"
# shellcheck disable=SC1090
source "$run_env"
[[ -n "${RUN_ID:-}" ]] || die "RUN_ID missing from $run_env"

log "Watching run ${RUN_ID}  (cap: 30 minutes)"

START=$(date +%s)
TIMEOUT=1800
LAST_STATUS=""

while :; do
    STATUS=$(aws_cli omics get-run --id "$RUN_ID" --query 'status' --output text)
    NOW=$(date +%s)
    ELAPSED=$((NOW - START))
    if [[ "$STATUS" != "$LAST_STATUS" ]]; then
        printf '[%4ds] status=%s\n' "$ELAPSED" "$STATUS"
        LAST_STATUS="$STATUS"
    fi
    case "$STATUS" in
        COMPLETED|FAILED|CANCELLED|DELETED) break ;;
    esac
    [[ $ELAPSED -lt $TIMEOUT ]] || die "TIMEOUT (still ${STATUS} after ${ELAPSED}s)"
    sleep 30
done

# -------- summary -------------------------------------------------------
log "Final summary:"
aws_cli omics get-run --id "$RUN_ID" \
    --query '{status:status,startTime:startTime,stopTime:stopTime,statusMessage:statusMessage,runOutputUri:runOutputUri,storageType:storageType}' \
    --output table

if [[ "$STATUS" == "COMPLETED" ]]; then
    log "Task summary:"
    aws_cli omics list-run-tasks --id "$RUN_ID" \
        --query 'items[].{name:name,status:status,instance:instanceType,cpus:cpus,memory:memory,startTime:startTime,stopTime:stopTime}' \
        --output table

    OUT_URI="s3://${BUCKET}/${BUCKET_PREFIX}/outputs/${RUN_ID}/"
    log "Outputs at ${OUT_URI}:"
    aws_cli s3 ls --recursive "$OUT_URI" | sed 's/^/  /'

    # Fetch flagstat + multiqc into docs/images/ for the README
    DOCS="${REPO_ROOT}/docs/images"
    mkdir -p "$DOCS"
    log "Downloading flagstat and MultiQC HTML to ${DOCS}/"
    aws_cli s3 cp \
        "${OUT_URI}sample01/aligned/sample01.flagstat.txt" \
        "${DOCS}/sample01.flagstat.txt" --quiet || warn "flagstat copy failed"
    aws_cli s3 cp \
        "${OUT_URI}sample01/multiqc/sample01_multiqc.html" \
        "${DOCS}/sample01_multiqc.html" --quiet || warn "multiqc HTML copy failed"

    if [[ -f "${DOCS}/sample01.flagstat.txt" ]]; then
        echo
        echo "=== flagstat ==="
        cat "${DOCS}/sample01.flagstat.txt"
    fi
else
    warn "Run ended in non-COMPLETED state: $STATUS"
    log "Failing-task details:"
    failing_task=$(aws_cli omics list-run-tasks --id "$RUN_ID" \
        --query 'items[?status==`FAILED`] | [0].taskId' --output text)
    if [[ -n "$failing_task" && "$failing_task" != "None" ]]; then
        aws_cli omics get-run-task --id "$RUN_ID" --task-id "$failing_task" --output json \
            | python3 -m json.tool 2>/dev/null || true
        log "CloudWatch log stream: run/${RUN_ID}/task/${failing_task}"
        aws_cli logs get-log-events \
            --log-group-name /aws/omics/WorkflowLog \
            --log-stream-name "run/${RUN_ID}/task/${failing_task}" \
            --start-from-head --output json \
            | python3 -c 'import json,sys; [print(e["message"]) for e in json.load(sys.stdin)["events"]]' \
            | sed 's/^/  /'
    fi
fi
