# module: elasticache

ElastiCache Serverless (Redis) for caching, sessions, rate limiting, and distributed locks.

## What it creates

- `aws_security_group` — ingress on port 6379 from `allowed_security_group_ids` only
- `aws_elasticache_serverless_cache` — Redis, scales automatically within `max_data_storage_gb` and `max_ecpu_per_second` bounds

## Why ElastiCache Serverless over a traditional cluster

Traditional ElastiCache requires choosing a node type (`cache.r7g.large`, etc.) and cluster size upfront. ElastiCache Serverless abstracts this: you set a data and compute ceiling, and AWS scales within that range automatically — the same trade-off as Aurora Limitless or Aurora Serverless v2 vs. provisioned instances.

## Inputs

| Variable | Type | Default | Description |
|---|---|---|---|
| `name` | string | — | Cache name |
| `vpc_id` | string | — | VPC ID |
| `private_subnet_ids` | list(string) | — | Private subnets for the cache |
| `allowed_security_group_ids` | list(string) | — | SGs permitted to reach port 6379 |
| `max_data_storage_gb` | number | `5` | Data ceiling in GB. Eviction applies at this limit |
| `max_ecpu_per_second` | number | `1000` | Compute ceiling. ~1000 eCPU ≈ 1 vCPU |
| `snapshot_retention_days` | number | `0` | Daily snapshots retained. `0` disables (dev) |

## Outputs

| Output | Description |
|---|---|
| `endpoint` | Primary endpoint address — use for writes and general connections |
| `reader_endpoint` | Reader endpoint — use for read-heavy cache operations |
| `port` | `6379` |
| `security_group_id` | Cache SG — use in `allowed_security_group_ids` if adding another layer |

## Typical uses in this stack

| Use case | Pattern |
|---|---|
| API response caching | Cache Aurora query results, invalidate on write |
| Session storage | Store session data keyed by session ID; ECS tasks are stateless |
| Rate limiting | `INCR` + `EXPIRE` per client IP or API key |
| Distributed locks | `SET key value NX PX ttl` across multiple worker tasks |

## Dev vs prod sizing

```hcl
# dev — minimal, no snapshots
max_data_storage_gb     = 1
max_ecpu_per_second     = 500
snapshot_retention_days = 0

# prod — room to grow, 3-day snapshot history
max_data_storage_gb     = 20
max_ecpu_per_second     = 5000
snapshot_retention_days = 3
```
