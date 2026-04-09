output "queue_url" {
  description = "Main queue URL. Inject as QUEUE_URL env var in the consumer service."
  value       = aws_sqs_queue.this.url
}

output "queue_arn" {
  value = aws_sqs_queue.this.arn
}

output "dlq_url" {
  value = aws_sqs_queue.dlq.url
}

output "dlq_arn" {
  value = aws_sqs_queue.dlq.arn
}

output "consumer_policy_arn" {
  description = "IAM policy ARN granting ReceiveMessage + DeleteMessage. Pass to ecs-service var.task_policy_arns."
  value       = aws_iam_policy.consumer.arn
}
