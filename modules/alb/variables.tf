variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "certificate_arn" {
  description = "ACM certificate ARN for the HTTPS listener."
  type        = string
}

variable "access_logs_bucket" {
  description = "S3 bucket name for ALB access logs. Set to null to disable."
  type        = string
  default     = null
}
