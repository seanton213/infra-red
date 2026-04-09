# bootstrap

One-time setup for Terraform remote state. Run this once per AWS account before deploying any environment.

## What it creates

| Resource | Purpose |
|---|---|
| `aws_s3_bucket` | Stores Terraform state files, versioned and encrypted |
| `aws_dynamodb_table` | State lock table — prevents concurrent applies |

The S3 bucket name includes the AWS account ID to guarantee global uniqueness: `{project}-terraform-state-{account_id}`.

## Why local state

This module uses local state intentionally. There is no remote backend to create the remote backend — applying this first makes the S3 bucket and DynamoDB table available for all subsequent environments.

## Usage

```bash
cd bootstrap
terraform init
terraform apply
```

After applying, copy the `backend_config_snippet` output into each environment's `backend.tf`, replacing the `<environment>` placeholder with `dev` or `prod`.

## Outputs

| Output | Description |
|---|---|
| `state_bucket` | S3 bucket name |
| `lock_table` | DynamoDB table name |
| `backend_config_snippet` | Ready-to-paste `backend "s3" {}` block |
