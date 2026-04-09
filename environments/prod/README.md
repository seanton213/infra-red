# environment: prod

Multi-AZ, high-availability production environment with autoscaling, deletion protection, and DLQ alerting.

## What it deploys

| Module | Config |
|---|---|
| `networking` | Three AZs (`us-east-1a/b/c`), one NAT per AZ (`ha_nat = true`) |
| `ecr` | One repository per service, 20-image retention |
| `alb` | Internet-facing, HTTPS only, Container Insights enabled |
| `ecs-service` | Two tasks per service, CPU-based autoscaling, Container Insights enabled |
| `aurora` | Limitless, `min_acu = 4`, `max_acu = 64`, one standby per shard (`compute_redundancy = 1`), 30-day backups, deletion protection |
| `elasticache` | Serverless Redis, 20 GB / 5000 eCPU ceiling, 3-day snapshots |
| `sqs` | Worker queue + DLQ, default 4-day retention, DLQ alarm → `alarm_topic_arn` |

## Prerequisites

Bootstrap must have been run once. See `../../bootstrap/`. GitHub Actions OIDC authentication must be configured in the AWS account.

## Usage

```bash
cd environments/prod
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

Or via the Makefile from the repo root:

```bash
make plan-prod
```

Prod applies run automatically on merge to `main` via GitHub Actions (`.github/workflows/terraform-apply.yml`), after dev has applied successfully.

## Variables

| Variable | Default | Description |
|---|---|---|
| `region` | `us-east-1` | AWS region |
| `project` | `exemplar` | Name prefix |
| `certificate_arn` | required | ACM certificate ARN for HTTPS |
| `alarm_topic_arn` | `null` | SNS topic for DLQ and CloudWatch alarm notifications |
| `services` | required | Map of service name → config (see `variables.tf`) |

## Autoscaling

Each service in `terraform.tfvars` may include an `autoscaling` block:

```hcl
autoscaling = {
  min_capacity       = 2
  max_capacity       = 10
  target_cpu_percent = 60
}
```

Scale-out cooldown is 60 seconds; scale-in is 300 seconds.

## Deletion protection

Aurora has `deletion_protection = true`. To destroy this environment you must first set `deletion_protection = false` and apply, then run `terraform destroy`.
