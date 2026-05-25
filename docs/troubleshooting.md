# Troubleshooting

The two failure modes that bite people most often when running this demo,
each pre-documented with the exact error string, root cause, and fix.

---

## 1. `Unable to access image URI: ...` — missing ECR repo policy

### Symptom

The HealthOmics run transitions `PENDING → RUNNING → STOPPING → FAILED`
within ~2 minutes, with a `statusMessage` like:

```
Unable to access image URI: <account>.dkr.ecr.<region>.amazonaws.com/...
Ensure the ECR private repository exists and has granted access for
the omics service principal to access the repository.
```

### Cause

Even with a perfectly-scoped IAM execution role, **HealthOmics also needs the
ECR repository itself to grant the `omics.amazonaws.com` service principal
pull access** via a repository-level resource policy. Cross-service ECR
access does not flow through the execution role alone.

### Fix

`scripts/setup-aws.sh` automatically attaches `aws/ecr-repo-policy.json` to
every repo it creates. If you created the repos manually or the policy was
removed, re-run:

```bash
bash scripts/setup-aws.sh
```

To verify the policy on an existing repo:

```bash
aws ecr get-repository-policy \
    --repository-name $ECR_PREFIX/fastp \
    --region $REGION \
    --profile $AWS_PROFILE \
    --query 'policyText' --output text | jq .
```

You should see a `Statement` with `"Service": "omics.amazonaws.com"` and the
three `ecr:Batch*` / `ecr:GetDownloadUrlForLayer` actions.

---

## 2. `ECR image URI: <something>:local has an invalid structure`

### Symptom

```
ECR image URI: fastp:local has an invalid structure.
Provide a valid ECR image URI and retry.
```

### Cause

HealthOmics validates every container URI before scheduling tasks. If a
fallback like `'fastp:local'` slips through (for example, from a Groovy
`System.getenv('FASTP_IMAGE') ?: 'fastp:local'` expression), the validator
rejects the run immediately.

### Fix

In this repo, the three container URIs are passed via the **run-parameters
JSON** so HealthOmics never has to consult the environment:

- `nextflow.config` declares `params.fastp_image / bwa_image / multiqc_image`
  as `null` (no env fallback).
- `parameter-template.json` lists them as required.
- `scripts/start-run.sh` reads the resolved ECR URIs from
  `containers/.images.env` (written by `build-and-push.sh`) and substitutes
  them into `aws/run-parameters.json` before calling `omics start-run`.

If you are adapting this layout for a different workflow, make sure all
container references are either:

1. Passed in via the run parameters (the approach used here), or
2. Hard-coded as ECR URIs in `nextflow.config`'s `process { container = ... }`
   directives — never via `System.getenv` with a non-ECR fallback.

---

## 3. `Command 'ps' required by nextflow to collect task metrics cannot be found`

### Symptom

The task fails with no other output and the stderr shows:

```
Command 'ps' required by nextflow to collect task metrics cannot be found
```

### Cause

Nextflow injects a small wrapper around every task script that calls `ps` to
sample task CPU / memory. Slim base images (`debian:*-slim`,
`python:*-slim`) do not include `procps` by default.

### Fix

Add `procps` to the runtime stage of any custom Dockerfile:

```dockerfile
RUN apt-get update && apt-get install --no-install-recommends -y \
        ca-certificates \
        procps \
    && rm -rf /var/lib/apt/lists/*
```

Both custom Dockerfiles in this repo
([`bwa-mem2-samtools`](../containers/bwa-mem2-samtools/Dockerfile) and
[`multiqc`](../containers/multiqc/Dockerfile)) already include this fix. The
`fastp` mirror inherits `procps` from the upstream `staphb/fastp` image.

---

## Reading CloudWatch logs

When `scripts/watch-run.sh` reports a failure, the run's task IDs appear in
the table. Each task has a CloudWatch log stream you can read directly:

```bash
RUN_ID=...        # from .run.env
TASK_ID=...       # from the failing-task table

aws logs get-log-events \
    --region $REGION --profile $AWS_PROFILE \
    --log-group-name /aws/omics/WorkflowLog \
    --log-stream-name "run/${RUN_ID}/task/${TASK_ID}" \
    --start-from-head \
    --output json | jq -r '.events[].message'
```

`watch-run.sh` automates this for the first failing task.
