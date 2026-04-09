variable "name" {
  description = "Cache name."
  type        = string
}

variable "vpc_id" {
  type = string
}

variable "private_subnet_ids" {
  type = list(string)
}

variable "allowed_security_group_ids" {
  description = "Security groups permitted to reach port 6379."
  type        = list(string)
}

variable "max_data_storage_gb" {
  description = "Maximum data storage in GB. Eviction occurs when this ceiling is reached."
  type        = number
  default     = 5
}

variable "max_ecpu_per_second" {
  description = "Maximum eCPU per second. 1000 eCPU ≈ 1 vCPU. Throttling occurs above this limit."
  type        = number
  default     = 1000
}

variable "snapshot_retention_days" {
  description = "Number of daily snapshots to retain. 0 disables snapshots (dev)."
  type        = number
  default     = 0
}
