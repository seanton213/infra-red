variable "name" {
  description = "Queue name. The DLQ will be named '{name}-dlq'."
  type        = string
}

variable "visibility_timeout_seconds" {
  description = "How long a received message is hidden from other consumers. Set >= your max task processing time."
  type        = number
  default     = 30
}

variable "message_retention_seconds" {
  description = "How long messages are retained if not consumed. Default 4 days."
  type        = number
  default     = 345600
}

variable "max_receive_count" {
  description = "Number of times a message can be received before being moved to the DLQ."
  type        = number
  default     = 3
}

variable "alarm_topic_arn" {
  description = "SNS topic ARN to notify when the DLQ is non-empty. Set to null to create the alarm without an action."
  type        = string
  default     = null
}
