variable "name" {
  description = "Name prefix applied to all resources."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "subnet_pairs" {
  description = <<-EOT
    Map of AZ => { public_cidr, private_cidr }.
    Each entry produces one public + one private subnet.

    Example:
      {
        "us-east-1a" = { public_cidr = "10.0.0.0/24", private_cidr = "10.0.10.0/24" }
        "us-east-1b" = { public_cidr = "10.0.1.0/24", private_cidr = "10.0.11.0/24" }
      }
  EOT
  type = map(object({
    public_cidr  = string
    private_cidr = string
  }))
}

variable "ha_nat" {
  description = "When true, provision one NAT gateway per AZ. When false, use a single NAT (cheaper for dev)."
  type        = bool
  default     = false
}
