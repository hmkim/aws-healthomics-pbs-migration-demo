# Prerequisites

A complete walk-through of the demo requires only the following on your local
machine plus an AWS account with permission to create the listed resources.

## Local tools

| Dependency | Minimum version | Why it's needed |
|---|---|---|
| **Docker Engine** | 25.x | Build / pull / push the three container images |
| **Docker buildx** | bundled with Docker 25 | Cross-platform builds with `--platform linux/amd64` |
| **AWS CLI v2** | 2.15+ | All AWS interactions (`sts`, `s3`, `iam`, `ecr`, `omics`, `logs`) |
| **bash** | 4+ | Scripts use `set -euo pipefail`, arrays, `${var:-default}` |
| **jq** *(optional)* | any | Pretty-printing run states (scripts use `python3` instead by default) |
| **zip / unzip** | any | Packaging the workflow definition |
| **Python** | 3.10+ | `scripts/make_test_data.py` (stdlib only) |
| **Nextflow CLI** *(optional)* | 25.10.0 | Local validation with `nextflow run -profile docker` before deploying |

Quick check that everything is available:

```bash
docker --version
aws --version
python3 --version
zip --version
which jq nextflow   # ok if missing
```

## AWS account requirements

The user (or the IAM principal you configure as `AWS_PROFILE` in
`config.env`) needs the permissions below. For ad-hoc usage these can be
granted via the `AdministratorAccess` managed policy; for tightened
production setups, the minimal policy is:

```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "S3DemoBucket",
            "Effect": "Allow",
            "Action": ["s3:ListBucket", "s3:GetBucketLocation",
                       "s3:GetObject", "s3:PutObject", "s3:DeleteObject"],
            "Resource": [
                "arn:aws:s3:::YOUR_BUCKET",
                "arn:aws:s3:::YOUR_BUCKET/YOUR_PREFIX/*"
            ]
        },
        {
            "Sid": "ECRRepoMgmt",
            "Effect": "Allow",
            "Action": ["ecr:CreateRepository", "ecr:DescribeRepositories",
                       "ecr:GetAuthorizationToken", "ecr:BatchCheckLayerAvailability",
                       "ecr:GetDownloadUrlForLayer", "ecr:BatchGetImage",
                       "ecr:PutImage", "ecr:InitiateLayerUpload",
                       "ecr:UploadLayerPart", "ecr:CompleteLayerUpload",
                       "ecr:SetRepositoryPolicy"],
            "Resource": "*"
        },
        {
            "Sid": "IAMRoleMgmt",
            "Effect": "Allow",
            "Action": ["iam:CreateRole", "iam:GetRole", "iam:PassRole",
                       "iam:PutRolePolicy", "iam:UpdateAssumeRolePolicy",
                       "iam:TagRole", "iam:ListRoles"],
            "Resource": "arn:aws:iam::*:role/YOUR_ROLE_NAME"
        },
        {
            "Sid": "HealthOmicsAll",
            "Effect": "Allow",
            "Action": ["omics:*"],
            "Resource": "*"
        },
        {
            "Sid": "CloudWatchLogsRead",
            "Effect": "Allow",
            "Action": ["logs:GetLogEvents", "logs:DescribeLogGroups",
                       "logs:DescribeLogStreams"],
            "Resource": "arn:aws:logs:*:*:log-group:/aws/omics/WorkflowLog:*"
        }
    ]
}
```

Replace `YOUR_BUCKET`, `YOUR_PREFIX`, `YOUR_ROLE_NAME` with the values you
choose in `config.env`.

## Region selection

HealthOmics is supported in a subset of AWS regions. As of this writing, the
demo has been verified in **`us-west-2`**. Other regions where HealthOmics is
generally available (e.g. `us-east-1`, `eu-west-1`, `ap-northeast-2`) should
also work — set `REGION` accordingly in `config.env`.

For the latest list of supported regions, see the
[HealthOmics regions and quotas](https://docs.aws.amazon.com/general/latest/gr/healthomics-quotas.html)
documentation.

## Cost notes

A full demo run touches three billable surfaces:

1. **HealthOmics workflow execution** — billed per task instance hour, with a
   minimum of 1 minute per task. The demo runs three tasks
   (`omics.c.xlarge`, `omics.c.2xlarge`, `omics.c.large`) for ~20 seconds
   each. Refer to [HealthOmics pricing](https://aws.amazon.com/omics/pricing/)
   for current rates.
2. **ECR storage** — three images totaling roughly 1.5 GB. Storage is billed
   per GB-month.
3. **S3 storage and request** — input + output objects total a few MB.
   Negligible for one-off demo runs.

The author observed the **first end-to-end run cost well under $1 USD** in
`us-west-2`, dominated by the HealthOmics task minutes. Long-term storage of
the ECR images is the only ongoing cost; `bash scripts/teardown.sh --full`
removes them.

These figures are point-in-time observations and not a substitute for the
official AWS pricing pages.
