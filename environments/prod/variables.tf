variable "region" {
  type    = string
  default = "us-east-1"
}

variable "project" {
  type    = string
  default = "exemplar"
}

variable "certificate_arn" {
  type = string
}

variable "alarm_topic_arn" {
  description = "SNS topic ARN for CloudWatch alarm notifications (e.g. DLQ depth). Set to null to disable."
  type        = string
  default     = null
}

variable "services" {
  type = map(object({
    image                  = string
    cpu                    = optional(number, 512)
    memory                 = optional(number, 1024)
    container_port         = optional(number, 8080)
    desired_count          = optional(number, 2)
    path_patterns          = optional(list(string), ["/*"])
    listener_rule_priority = optional(number, 100)
    environment            = optional(map(string), {})
    autoscaling = optional(object({
      min_capacity       = number
      max_capacity       = number
      target_cpu_percent = number
    }), null)
  }))
}
