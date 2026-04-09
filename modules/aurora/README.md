# module: aurora

Aurora Limitless Database (PostgreSQL) — horizontally sharded, multi-writer. All writes go to a single shard group endpoint; Aurora routes them internally across shards.

## What it creates

- `random_password` — 32-character master password
- `aws_ssm_parameter` — stores the password as a `SecureString` at `/{project}/{environment}/db/password`
- `aws_db_subnet_group` — spans all provided private subnets
- `aws_security_group` — ingress on port 5432 from `allowed_security_group_ids` only
- `aws_rds_cluster` (`cluster_mode = "limitless"`) — Aurora PostgreSQL 16, encrypted storage, automated backups
- `aws_rds_shard_group` — the distributed compute layer; exposes the connection endpoint

## Why Aurora Limitless over standard Aurora or RDS

| | RDS | Aurora Serverless v2 | Aurora Limitless |
|---|---|---|---|
| Write scaling | Single instance, manual resize | Single writer node | Horizontal — multiple shards, auto-added |
| Read scaling | Read replicas (manual) | Reader endpoint | Handled internally by the shard group |
| Storage | Pre-allocated, you manage cap | Shared, auto to 128 TiB | Shared, auto to 128 TiB |
| HA | Multi-AZ cold standby | Promote reader (~30s) | `compute_redundancy = 1` per shard (~30s) |
| Instance management | You size instances | You size `min/max` ACU | None — shard group manages compute |

## Inputs

| Variable | Type | Default | Description |
|---|---|---|---|
| `identifier` | string | — | Cluster and shard group identifier |
| `project` | string | — | Used in SSM parameter path |
| `environment` | string | — | Used in SSM parameter path |
| `vpc_id` | string | — | VPC ID |
| `private_subnet_ids` | list(string) | — | Private subnets for the DB subnet group |
| `allowed_security_group_ids` | list(string) | — | SGs permitted to reach port 5432 |
| `db_name` | string | `app` | Initial database name |
| `username` | string | `postgres` | Master username |
| `engine_version` | string | `16.4` | Aurora PostgreSQL version (16+ required for Limitless) |
| `min_acu` | number | `2` | Minimum ACUs per shard — floor to avoid cold starts |
| `max_acu` | number | `16` | Maximum ACUs per shard — new shards added before this is reached |
| `compute_redundancy` | number | `0` | `0` = no standby (dev), `1` = one standby per shard (prod) |
| `deletion_protection` | bool | `false` | Prevents accidental cluster deletion |
| `backup_retention_days` | number | `7` | Automated backup retention |

## Outputs

| Output | Description |
|---|---|
| `endpoint` | Shard group writer endpoint — use this for all connections |
| `port` | `5432` |
| `db_name` | Initial database name |
| `username` | Master username |
| `password_ssm_arn` | SSM parameter ARN — pass to `ecs-service` `secret_arns` |
| `security_group_id` | DB security group — pass to `allowed_security_group_ids` of downstream modules |

## Region availability

Aurora Limitless requires Aurora PostgreSQL 16+ and is available in select regions (us-east-1, us-west-2, eu-west-1, ap-southeast-1, and others). Check [AWS docs](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-limitless.html) before deploying to a new region.

## Testing

```bash
cd modules/aurora
terraform init -backend=false
terraform test   # mock apply, zero deps, ~10s
```

Or from the repo root (runs all modules):

```bash
make test
```
