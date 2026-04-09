variable "name" {
  description = "Service name (e.g. 'api', 'worker')."
  type        = string
}

variable "cluster_name" {
  description = "ECS cluster name."
  type        = string
}

variable "vpc_id" {
  type = string
}

variable "private_subnet_ids" {
  type = list(string)
}

variable "alb_security_group_id" {
  type = string
}

variable "https_listener_arn" {
  type = string
}

variable "image" {
  description = "Docker image URI including tag."
  type        = string
}

variable "cpu" {
  description = "Fargate CPU units (256, 512, 1024, 2048, 4096)."
  type        = number
  default     = 256
}

variable "memory" {
  description = "Fargate memory in MiB."
  type        = number
  default     = 512
}

variable "container_port" {
  type    = number
  default = 8080
}

variable "desired_count" {
  type    = number
  default = 1
}

variable "environment" {
  description = "Plain-text environment variables injected into the container."
  type        = map(string)
  default     = {}
}

variable "secret_arns" {
  description = "Map of env var name => SSM parameter ARN. Values are injected as secrets."
  type        = map(string)
  default     = {}
  sensitive   = true
}

variable "task_policy_arns" {
  description = "Additional IAM policy ARNs attached to the task role."
  type        = list(string)
  default     = []
}

variable "sidecars" {
  description = "Additional container definitions (e.g. Datadog agent, OTEL collector)."
  type        = any
  default     = []
}

variable "volumes" {
  description = "EFS or bind-mount volumes to attach to the task."
  type = list(object({
    name = string
  }))
  default = []
}

variable "health_check" {
  description = "Container-level health check. null = disabled."
  type = object({
    command      = string
    interval     = optional(number, 30)
    timeout      = optional(number, 5)
    retries      = optional(number, 3)
    start_period = optional(number, 60)
  })
  default = null
}

variable "health_check_path" {
  description = "ALB target group health check HTTP path."
  type        = string
  default     = "/health"
}

variable "path_patterns" {
  description = "ALB listener rule path patterns to forward to this service."
  type        = list(string)
  default     = ["/*"]
}

variable "listener_rule_priority" {
  description = "ALB listener rule priority (1-50000). Lower = evaluated first."
  type        = number
  default     = 100
}

variable "log_retention_days" {
  type    = number
  default = 30
}

variable "autoscaling" {
  description = "Set to null to disable autoscaling."
  type = object({
    min_capacity       = number
    max_capacity       = number
    target_cpu_percent = number
  })
  default = null
}
