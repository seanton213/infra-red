##
## modules/elasticache/main.tf
##
## ElastiCache Serverless (Redis) for caching and session storage.
##
## ElastiCache Serverless eliminates node type selection and cluster sizing.
## Capacity is expressed in GB of data and eCPU/second — it scales automatically
## within those bounds, similar to Aurora Serverless v2 for compute.
##
## Typical uses in this stack:
##   - API response caching (reduces Aurora read load)
##   - Session storage (stateless ECS tasks share session data via Redis)
##   - Rate limiting counters
##   - Distributed locks between worker tasks
##

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# ── Security group ──────────────────────────────────────────────────────────────

resource "aws_security_group" "this" {
  name        = "${var.name}-redis"
  description = "ElastiCache Serverless access for ${var.name}"
  vpc_id      = var.vpc_id

  ingress {
    description     = "Redis from app"
    from_port       = 6379
    to_port         = 6379
    protocol        = "tcp"
    security_groups = var.allowed_security_group_ids
  }

  tags = { Name = "${var.name}-redis" }
}

# ── ElastiCache Serverless cache ────────────────────────────────────────────────
#
# cache_usage_limits controls the scaling ceiling.
# ElastiCache Serverless scales within these bounds automatically — no manual
# node resizing or cluster reconfiguration.
#
# data_storage.maximum: max GB of data stored. Eviction begins when this is hit
#   unless your eviction policy (e.g. allkeys-lru) reclaims space proactively.
# ecpu_per_second.maximum: max compute. 1000 eCPU ≈ 1 vCPU equivalent.

resource "aws_elasticache_serverless_cache" "this" {
  engine = "redis"
  name   = var.name

  cache_usage_limits {
    data_storage {
      maximum = var.max_data_storage_gb
      unit    = "GB"
    }
    ecpu_per_second {
      maximum = var.max_ecpu_per_second
    }
  }

  subnet_ids         = var.private_subnet_ids
  security_group_ids = [aws_security_group.this.id]

  # Snapshots let you restore the cache after a failure or blue/green swap.
  # Set to 0 in dev to save cost; prod should retain at least 1.
  snapshot_retention_limit = var.snapshot_retention_days
}
