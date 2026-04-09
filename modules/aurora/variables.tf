variable "identifier" {
  description = "Aurora cluster and shard group identifier."
  type        = string
}

variable "project" {
  type = string
}

variable "environment" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "private_subnet_ids" {
  type = list(string)
}

variable "allowed_security_group_ids" {
  description = "Security groups permitted to reach port 5432."
  type        = list(string)
}

variable "db_name" {
  type    = string
  default = "app"
}

variable "username" {
  type    = string
  default = "postgres"
}

variable "engine_version" {
  description = "Aurora PostgreSQL engine version. Limitless requires 16+."
  type        = string
  default     = "16.4"
}

variable "min_acu" {
  description = <<-EOT
    Minimum Aurora Capacity Units per shard.
    Shards will not scale below this floor — set higher to avoid cold start latency.
    Dev: 2 (minimum supported). Prod: 4–8 for predictable baseline.
  EOT
  type        = number
  default     = 2
}

variable "max_acu" {
  description = <<-EOT
    Maximum Aurora Capacity Units per shard.
    Aurora adds new shards before any single shard reaches this ceiling,
    so this bounds per-shard load, not total cluster capacity.
    Dev: 16. Prod: 64–128 depending on expected peak per-shard throughput.
  EOT
  type        = number
  default     = 16
}

variable "compute_redundancy" {
  description = <<-EOT
    Number of standby replicas per shard.
    0 = no standby (dev — cheaper, shards restart without a hot standby).
    1 = one standby per shard (prod — HA, ~30s failover per shard on failure).
  EOT
  type        = number
  default     = 0

  validation {
    condition     = contains([0, 1], var.compute_redundancy)
    error_message = "compute_redundancy must be 0 (no standby) or 1 (one standby per shard)."
  }
}

variable "deletion_protection" {
  type    = bool
  default = false
}

variable "backup_retention_days" {
  type    = number
  default = 7
}
