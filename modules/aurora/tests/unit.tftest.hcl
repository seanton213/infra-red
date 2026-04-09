##
## modules/aurora/tests/unit.tftest.hcl
##
## Simulated apply tests for the Aurora Limitless module.
## Uses mock_provider — no AWS account, credentials, or Docker required.
##
## command = apply performs a full mock apply:
##   - Computed values are resolved (mock provider generates them)
##   - Postconditions and check blocks are evaluated
##   - Output values are available for assertion
##   - State carries forward between run blocks
##
## command = plan is used only where the assertion is about config-time
## values (e.g. validation rules that fire before apply).
##
## Usage:
##   cd modules/aurora && terraform test
##

mock_provider "aws" {}
mock_provider "random" {}

# ── Shared variables ────────────────────────────────────────────────────────────

variables {
  identifier                 = "test-aurora"
  project                    = "test"
  environment                = "test"
  vpc_id                     = "vpc-00000000000000001"
  private_subnet_ids         = ["subnet-00000000000000001", "subnet-00000000000000002"]
  allowed_security_group_ids = ["sg-00000000000000001"]
}

# ── Dev config: mock apply, check computed values and postconditions ─────────────
#
# command = apply goes further than plan:
#   - mock provider resolves all (known after apply) attributes
#   - postconditions on aws_rds_shard_group are evaluated
#   - output values (endpoint, port, etc.) are populated and assertable

run "dev_apply" {
  command = apply

  variables {
    min_acu             = 2
    max_acu             = 16
    compute_redundancy  = 0
    deletion_protection = false
  }

  # Cluster config
  assert {
    condition     = aws_rds_cluster.this.cluster_scalability_type == "limitless"
    error_message = "Cluster must use cluster_scalability_type = limitless."
  }

  assert {
    condition     = aws_rds_cluster.this.engine == "aurora-postgresql"
    error_message = "Cluster must use aurora-postgresql engine."
  }

  assert {
    condition     = aws_rds_cluster.this.storage_encrypted == true
    error_message = "Storage encryption must be enabled."
  }

  assert {
    condition     = aws_rds_cluster.this.deletion_protection == false
    error_message = "Dev should not have deletion protection."
  }

  assert {
    condition     = aws_rds_cluster.this.skip_final_snapshot == true
    error_message = "Dev should skip final snapshot on deletion."
  }

  # Shard group config
  assert {
    condition     = aws_rds_shard_group.this.min_acu == 2
    error_message = "Dev min_acu should be 2."
  }

  assert {
    condition     = aws_rds_shard_group.this.max_acu == 16
    error_message = "Dev max_acu should be 16."
  }

  assert {
    condition     = aws_rds_shard_group.this.compute_redundancy == 0
    error_message = "Dev should have compute_redundancy = 0."
  }

  # Outputs — only assertable after apply, not plan
  assert {
    condition     = output.port == 5432
    error_message = "Aurora must expose port 5432."
  }

  assert {
    condition     = output.db_name == "app"
    error_message = "Default db_name should be 'app'."
  }

  assert {
    condition     = output.username == "postgres"
    error_message = "Default username should be 'postgres'."
  }

  assert {
    condition     = output.password_ssm_arn != ""
    error_message = "password_ssm_arn must be populated after apply."
  }

  assert {
    condition     = output.security_group_id != ""
    error_message = "security_group_id must be populated after apply."
  }
}

# ── Prod config: higher ACU, standby, deletion protection ──────────────────────

run "prod_apply" {
  command = apply

  variables {
    min_acu               = 4
    max_acu               = 64
    compute_redundancy    = 1
    deletion_protection   = true
    backup_retention_days = 30
  }

  assert {
    condition     = aws_rds_shard_group.this.compute_redundancy == 1
    error_message = "Prod must have compute_redundancy = 1 (one standby per shard)."
  }

  assert {
    condition     = aws_rds_cluster.this.deletion_protection == true
    error_message = "Prod must have deletion protection enabled."
  }

  assert {
    condition     = aws_rds_cluster.this.backup_retention_period == 30
    error_message = "Prod backup retention should be 30 days."
  }

  assert {
    condition     = aws_rds_cluster.this.skip_final_snapshot == false
    error_message = "Prod must take a final snapshot on deletion."
  }
}

# ── SSM parameter — path and type checked after apply ──────────────────────────

run "ssm_parameter" {
  command = apply

  assert {
    condition     = aws_ssm_parameter.db_password.name == "/test/test/db/password"
    error_message = "SSM parameter must follow /{project}/{environment}/db/password."
  }

  assert {
    condition     = aws_ssm_parameter.db_password.type == "SecureString"
    error_message = "SSM parameter must be SecureString."
  }
}

# ── Security group ──────────────────────────────────────────────────────────────

run "security_group" {
  command = apply

  assert {
    condition     = one([for r in aws_security_group.this.ingress : r]).from_port == 5432
    error_message = "Security group must allow ingress on port 5432."
  }

  assert {
    condition     = one([for r in aws_security_group.this.ingress : r]).to_port == 5432
    error_message = "Security group ingress must be limited to port 5432."
  }
}

# ── Validation rule fires at plan time — use command = plan ────────────────────
#
# Input validation (variable blocks with validation{}) runs before apply,
# so plan is the right command here. expect_failures confirms the rule fires.

run "invalid_compute_redundancy_rejected" {
  command = plan

  variables {
    compute_redundancy = 2
  }

  expect_failures = [var.compute_redundancy]
}
