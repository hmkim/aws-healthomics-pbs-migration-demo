#!/usr/bin/env bash
# ---------------------------------------------------------------
# setup-aws.sh -- one-shot, idempotent AWS provisioning for the demo.
#
# Creates (or finds existing):
#   * S3 bucket prefix   s3://$BUCKET/$BUCKET_PREFIX/
#   * IAM role           $ROLE_NAME (trust=omics, scoped inline policy)
#   * 3 ECR repos        $ECR_PREFIX/{fastp,bwa-mem2-samtools,multiqc}
#                        with a repo-level policy granting omics service-principal pull
#
# Re-running this script is safe (no-op if everything exists).
# ---------------------------------------------------------------
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
# shellcheck source=./_lib.sh
source "${SCRIPT_DIR}/_lib.sh"

load_config
require_command aws

log "AWS profile : $AWS_PROFILE"
log "Region      : $REGION"
log "Account ID  : $ACCOUNT_ID"
caller=$(aws_cli sts get-caller-identity --query 'Arn' --output text 2>/dev/null) \
    || die "aws sts get-caller-identity failed; check AWS_PROFILE / credentials"
log "Caller ARN  : $caller"

# -------- S3 prefix -----------------------------------------------------
log "Ensuring S3 prefix s3://${BUCKET}/${BUCKET_PREFIX}/"
if aws_cli s3api head-bucket --bucket "$BUCKET" 2>/dev/null; then
    aws_cli s3api put-object --bucket "$BUCKET" --key "${BUCKET_PREFIX}/.keep" --content-length 0 >/dev/null
    log "  prefix marker uploaded (.keep)"
else
    die "bucket s3://${BUCKET} not accessible to ${AWS_PROFILE}; create it first or fix permissions"
fi

# -------- IAM role ------------------------------------------------------
trust="${REPO_ROOT}/aws/trust-policy.json"
policy_template="${REPO_ROOT}/aws/omics-execution-policy.json.template"
policy_rendered="${REPO_ROOT}/aws/omics-execution-policy.json"

[[ -f "$trust"           ]] || die "missing $trust"
[[ -f "$policy_template" ]] || die "missing $policy_template"

log "Rendering execution policy with BUCKET=${BUCKET} BUCKET_PREFIX=${BUCKET_PREFIX}"
sed -e "s|\${BUCKET}|${BUCKET}|g" \
    -e "s|\${BUCKET_PREFIX}|${BUCKET_PREFIX}|g" \
    "$policy_template" > "$policy_rendered"

log "Ensuring IAM role: ${ROLE_NAME}"
if aws_cli iam get-role --role-name "$ROLE_NAME" >/dev/null 2>&1; then
    log "  role already exists -- updating trust + inline policy"
    aws_cli iam update-assume-role-policy --role-name "$ROLE_NAME" \
            --policy-document "file://${trust}" >/dev/null
else
    aws_cli iam create-role --role-name "$ROLE_NAME" \
            --assume-role-policy-document "file://${trust}" \
            --description "Execution role for the PBS-to-HealthOmics demo workflow" \
            --tags Key=demo,Value=pbs-to-healthomics >/dev/null
    log "  role created"
fi

aws_cli iam put-role-policy --role-name "$ROLE_NAME" \
        --policy-name OmicsExecutionPolicy \
        --policy-document "file://${policy_rendered}"
ROLE_ARN=$(aws_cli iam get-role --role-name "$ROLE_NAME" --query 'Role.Arn' --output text)
log "  role ARN    : $ROLE_ARN"

# -------- ECR repos -----------------------------------------------------
ecr_policy="${REPO_ROOT}/aws/ecr-repo-policy.json"
[[ -f "$ecr_policy" ]] || die "missing $ecr_policy"

for repo_basename in fastp bwa-mem2-samtools multiqc; do
    repo="${ECR_PREFIX}/${repo_basename}"
    log "Ensuring ECR repo: ${repo}"
    if aws_cli ecr describe-repositories --repository-names "$repo" >/dev/null 2>&1; then
        log "  repo exists"
    else
        aws_cli ecr create-repository --repository-name "$repo" \
                --image-scanning-configuration scanOnPush=false \
                --tags Key=demo,Value=pbs-to-healthomics >/dev/null
        log "  repo created"
    fi
    aws_cli ecr set-repository-policy --repository-name "$repo" \
            --policy-text "file://${ecr_policy}" >/dev/null
    log "  repo policy attached (omics.amazonaws.com pull)"
done

cat <<EOF

============================================================
setup-aws.sh: complete

  S3 prefix      : s3://${BUCKET}/${BUCKET_PREFIX}/
  IAM role ARN   : ${ROLE_ARN}
  ECR registry   : $(registry)
  ECR repos      : ${ECR_PREFIX}/fastp
                   ${ECR_PREFIX}/bwa-mem2-samtools
                   ${ECR_PREFIX}/multiqc
============================================================

Next:  bash scripts/build-and-push.sh all
EOF
