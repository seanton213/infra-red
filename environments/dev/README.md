# environment: dev

Single-AZ, minimal-cost development environment. Structurally identical to prod — only sizing and HA settings differ.

## What it deploys

| Module | Config |
|---|---|
| `networking` | Two AZs (`us-east-1a/b`), one shared NAT gateway (`ha_nat = false`) |
| `ecr` | One repository per service, 10-image retention |
| `alb` | Internet-facing, HTTPS only (HTTP redirects) |
| `ecs-service` | One task per service, no autoscaling, Container Insights disabled |
| `aurora` | Limitless, `min_acu = 2`, `max_acu = 16`, no standby (`compute_redundancy = 0`) |
| `elasticache` | Serverless Redis, 1 GB / 500 eCPU ceiling, no snapshots |
| `sqs` | Worker queue + DLQ, 1-day message retention, no alarm action |

## Prerequisites

Bootstrap must have been run once to create the S3 state bucket and DynamoDB lock table. See `../../bootstrap/`.

## Usage

```bash
cd environments/dev
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

Or via the Makefile from the repo root:

```bash
make plan-dev
```

## Local testing (no AWS required)

```bash
# Unit tests — mock apply, zero deps, no Docker
make test

# Full-stack local workflow with MiniStack
make local-up            # start MiniStack
make local-bootstrap     # create state bucket + lock table in MiniStack (once per local-up)
make local-apply-dev     # apply — state persists in MiniStack S3 between runs
make local-plan-dev      # plan only (stateless, skips bootstrap)
make local-down          # stop and clean up
```

## Environment variables injected into every service

| Variable | Source |
|---|---|
| `DB_HOST` | Aurora shard group endpoint |
| `DB_PORT` | `5432` |
| `DB_NAME` | Aurora database name |
| `DB_USER` | Aurora master username |
| `DB_PASSWORD` | Injected as secret from SSM |
| `REDIS_ENDPOINT` | ElastiCache Serverless primary endpoint |
| `REDIS_PORT` | `6379` |
| `QUEUE_URL` | SQS worker queue URL |

The `worker` service additionally receives the SQS consumer IAM policy via `task_policy_arns`.
