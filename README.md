# infra-red

> _/ˈɪnfrəˌrɛd/_ — invisible to the naked eye, yet responsible for all the heat.

A production-style Terraform repository demonstrating infrastructure for a containerized web application on AWS.

## Stack

- **Networking** — VPC, public/private subnets, NAT gateway
- **Compute** — ECS Fargate (app + worker services)
- **Container registry** — ECR with immutable tags, scan on push, lifecycle policy
- **Database** — Aurora Limitless (PostgreSQL, horizontally sharded multi-writer)
- **Cache** — ElastiCache Serverless (Redis) for sessions, caching, rate limiting
- **Async messaging** — SQS with dead-letter queue, consumer IAM policy, DLQ alarm
- **Load balancing** — ALB with HTTPS redirect and target group health checks
- **Secrets** — SSM Parameter Store integration
- **State** — S3 backend with DynamoDB locking
- **CI/CD** — GitHub Actions (plan on PR, apply on merge)

## Structure

```
.
├── bootstrap/          # One-time setup: S3 state bucket + DynamoDB lock table
├── modules/
│   ├── networking/     # VPC, subnets, NAT, route tables
│   ├── alb/            # Application load balancer + listeners
│   ├── ecs-service/    # Fargate service + task definition (reusable)
│   ├── aurora/         # Aurora Limitless cluster + shard group
│   ├── elasticache/    # ElastiCache Serverless (Redis)
│   ├── sqs/            # SQS queue + DLQ + consumer IAM policy + alarm
│   └── ecr/            # ECR repository + lifecycle policy
└── environments/
    ├── dev/            # Dev workspace — minimal sizing, single-AZ, no shard standby
    └── prod/           # Prod workspace — HA, standby per shard, autoscaling
```

## Prerequisites

- Terraform >= 1.7
- `tflocal` for MiniStack targets: `pip install terraform-local`
- Docker + Compose for MiniStack targets

## Usage

All common workflows are available via `make`. Run `make help` to list targets.

### Testing (no AWS account or Docker required)

Tests use Terraform's native `mock_provider` with `command = apply` — a full simulated apply with no credentials, no network calls, and no Docker. Computed values are resolved, postconditions are evaluated, and output values are asserted.

```bash
make test
```

### Validate and dry-run

```bash
make fmt              # check formatting
make validate-dev     # terraform validate, no backend
make validate-prod

make plan-dev         # terraform plan against real AWS (read-only)
make plan-prod
```

### Local integration with MiniStack

Requires Docker and the AWS CLI (any version, used only to create local state resources).

```bash
make local-up           # start MiniStack
make local-bootstrap    # create state bucket + lock table inside MiniStack (once)
make local-apply-dev    # apply dev — state stored in MiniStack S3, persists between runs
make local-plan-dev     # plan only (stateless, no bootstrap needed)
make local-down         # stop and remove volumes
```

MiniStack is free, MIT-licensed, and covers the full stack — ECS, ALB, RDS (real Postgres containers), ElastiCache (real Redis containers), SQS, S3, DynamoDB, SSM, IAM, ACM — no auth token or account needed.

### Deploying to real AWS

The `bootstrap/` directory creates the S3 state bucket and DynamoDB lock table in a real AWS account. This is only needed for real deployment — MiniStack local testing uses `make local-bootstrap` instead.

```bash
# One-time per AWS account
cd bootstrap && terraform init && terraform apply

# Then fill in the account ID in environments/dev/backend.tf and environments/prod/backend.tf
make plan-dev    # terraform plan against real AWS (read-only)
make plan-prod
```

## Design decisions

- **Aurora Limitless over RDS/Serverless v2** — Limitless uses a distributed router + shard architecture, giving horizontal write scale-out without any app changes. Writes are not bounded to a single node. `compute_redundancy = 1` in prod gives one hot standby per shard (~30s failover). See `modules/aurora/` for details.
- **Modules take no provider blocks** — providers are configured in the root and passed down, keeping modules reusable across accounts.
- **`for_each` over `count`** — services and subnets are keyed by name so plan diffs are stable when adding/removing resources mid-list.
- **Secrets never in state** — Aurora passwords are generated with `random_password` and stored in SSM; the plaintext value is marked `sensitive = true` and never surfaced in outputs.
- **`moved` blocks** — included in modules to document renames without destroying resources.
- **Separate bootstrap** — state bucket lives outside the main state to avoid the chicken-and-egg problem.
- **Two-layer testing** — `terraform test` with `mock_provider` for zero-dependency unit tests; MiniStack + `tflocal` for local integration (free, full stack). See `modules/aurora/tests/` and the `Makefile`.
