##
## modules/aurora/main.tf
##
## Aurora Limitless Database (horizontally sharded, multi-writer) with:
##   - Shared cluster storage — auto-scales to 128 TiB, no pre-allocation
##   - Distributed router + shards — Aurora manages write sharding internally
##   - Single shard group endpoint — zero app changes to scale writes horizontally
##   - No instance management — compute is fully managed by the shard group
##   - Randomly generated master password stored in SSM
##
## Architecture:
##   aws_rds_cluster (cluster_scalability_type = "limitless")
##     └── aws_rds_shard_group  ← the distributed compute layer
##           ├── shard 0  (writer)
##           ├── shard 1  (writer)
##           └── shard N  (writer, auto-added as max_acu demand increases)
##
## Connection: all app traffic goes to the shard group endpoint. Aurora's
## distributed router parses SQL and routes each statement to the correct shard.
## Writes are NOT limited to a single node — this is the key difference from
## standard Aurora (one writer) or Serverless v2 (one writer, N readers).
##
## Region availability: Aurora Limitless requires Aurora PostgreSQL 16+ and is
## available in us-east-1, us-west-2, eu-west-1, ap-southeast-1, and others.
## Check the AWS docs for the current region list before deploying.
##

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.56" # aws_rds_shard_group added in 5.56
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

# ── Password ────────────────────────────────────────────────────────────────────

resource "random_password" "db" {
  length           = 32
  special          = true
  override_special = "!#$%&*()-_=+[]{}<>:?"
}

resource "aws_ssm_parameter" "db_password" {
  name        = "/${var.project}/${var.environment}/db/password"
  type        = "SecureString"
  value       = random_password.db.result
  description = "Aurora Limitless master password for ${var.identifier}"

  lifecycle {
    ignore_changes = [value]
  }
}

# ── Networking ──────────────────────────────────────────────────────────────────

resource "aws_db_subnet_group" "this" {
  name       = var.identifier
  subnet_ids = var.private_subnet_ids
  tags       = { Name = var.identifier }
}

resource "aws_security_group" "this" {
  name        = "${var.identifier}-aurora"
  description = "Aurora Limitless access for ${var.identifier}"
  vpc_id      = var.vpc_id

  ingress {
    description     = "Postgres from app"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = var.allowed_security_group_ids
  }

  tags = { Name = "${var.identifier}-aurora" }
}

# ── Aurora Limitless cluster ────────────────────────────────────────────────────
#
# cluster_scalability_type = "limitless" switches Aurora from the single-writer model
# to the distributed router + shard architecture. The cluster itself holds no compute —
# that is entirely delegated to the aws_rds_shard_group below.
#
# Notable differences from standard Aurora:
#   - No serverlessv2_scaling_configuration block (shard group owns scaling)
#   - No aws_rds_cluster_instance resources (no instances to manage)
#   - No reader_endpoint (the shard group endpoint handles all routing)
#   - No multi_az flag (HA is controlled by compute_redundancy on the shard group)

resource "aws_rds_cluster" "this" {
  cluster_identifier = var.identifier
  cluster_scalability_type = "limitless"

  engine         = "aurora-postgresql"
  engine_version = var.engine_version

  database_name   = var.db_name
  master_username = var.username
  master_password = random_password.db.result

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.this.id]

  storage_encrypted   = true
  deletion_protection = var.deletion_protection

  backup_retention_period      = var.backup_retention_days
  preferred_backup_window      = "03:00-04:00"
  preferred_maintenance_window = "mon:04:00-mon:05:00"

  enabled_cloudwatch_logs_exports = ["postgresql"]

  skip_final_snapshot = !var.deletion_protection

  lifecycle {
    ignore_changes = [master_password]
  }
}

# ── Shard group ─────────────────────────────────────────────────────────────────
#
# The shard group is the actual compute layer for Aurora Limitless. It:
#   - Exposes a single endpoint that the app connects to (like any Postgres host)
#   - Internally routes writes to the correct shard based on the partition key
#   - Adds shards automatically when ACU demand approaches max_acu
#   - Removes shards when demand drops (scales to min_acu)
#
# max_acu:  ceiling per shard. Aurora adds more shards before any shard exceeds
#           this limit, so horizontal scale-out is automatic.
# min_acu:  floor per shard. Prevents shards from scaling below this (cold start
#           risk). Set higher in prod for predictable low-latency behavior.
#
# compute_redundancy:
#   0 = no standby per shard (dev — cheaper, tolerates shard restarts)
#   1 = one standby per shard (prod — HA, failover within ~30s per shard)

resource "aws_rds_shard_group" "this" {
  db_shard_group_identifier = var.identifier
  db_cluster_identifier  = aws_rds_cluster.this.cluster_identifier

  max_acu            = var.max_acu
  min_acu            = var.min_acu
  compute_redundancy = var.compute_redundancy

  tags = { Name = var.identifier }

  # Postconditions run after apply (real or mock). They validate runtime state
  # that cannot be checked at plan time — e.g. computed values from AWS.
  lifecycle {
    postcondition {
      condition     = self.min_acu < self.max_acu
      error_message = "min_acu (${self.min_acu}) must be less than max_acu (${self.max_acu})."
    }

    postcondition {
      condition     = self.endpoint != ""
      error_message = "Shard group must have a non-empty endpoint after creation."
    }
  }
}
