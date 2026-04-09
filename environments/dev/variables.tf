variable "region" {
  type    = string
  default = "us-east-1"
}

variable "project" {
  type    = string
  default = "exemplar"
}

variable "certificate_arn" {
  description = "ACM certificate ARN for the ALB HTTPS listener."
  type        = string
}

variable "services" {
  description = <<-EOT
    Map of service name => service config.
    Passed through to the ecs-service module for each entry.
  EOT
  type = map(object({
    image                  = string
    cpu                    = optional(number, 256)
    memory                 = optional(number, 512)
    container_port         = optional(number, 8080)
    desired_count          = optional(number, 1)
    path_patterns          = optional(list(string), ["/*"])
    listener_rule_priority = optional(number, 100)
    environment            = optional(map(string), {})
  }))
}
