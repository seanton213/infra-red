##
## modules/sqs/main.tf
##
## SQS queue with dead-letter queue (DLQ) and a reusable consumer IAM policy.
##
## Pattern:
##   Producer calls SendMessage on the main queue.
##   Consumer calls ReceiveMessage + DeleteMessage on the main queue.
##   After var.max_receive_count failed attempts, the message is moved to the DLQ.
##   A CloudWatch alarm fires when the DLQ is non-empty, indicating poison messages.
##
## IAM wiring:
##   Pass consumer_policy_arn to the ecs-service module's task_policy_arns to
##   grant the task role permission to consume from the queue.
##

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# ── Dead-letter queue ───────────────────────────────────────────────────────────

resource "aws_sqs_queue" "dlq" {
  name = "${var.name}-dlq"

  # Messages in the DLQ are kept long enough for engineers to inspect and replay.
  message_retention_seconds = 1209600 # 14 days

  kms_master_key_id = "alias/aws/sqs"
}

# ── Main queue ──────────────────────────────────────────────────────────────────

resource "aws_sqs_queue" "this" {
  name = var.name

  visibility_timeout_seconds = var.visibility_timeout_seconds
  message_retention_seconds  = var.message_retention_seconds

  kms_master_key_id = "alias/aws/sqs"

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = var.max_receive_count
  })
}

resource "aws_sqs_queue_redrive_allow_policy" "dlq" {
  queue_url = aws_sqs_queue.dlq.id

  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns   = [aws_sqs_queue.this.arn]
  })
}

# ── Consumer IAM policy ─────────────────────────────────────────────────────────
#
# Attach consumer_policy_arn to the ECS task role of any service that consumes
# this queue. It grants the minimum permissions needed to poll and delete messages.

resource "aws_iam_policy" "consumer" {
  name        = "${var.name}-sqs-consumer"
  description = "Allows consuming messages from the ${var.name} SQS queue."

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "sqs:ReceiveMessage",
        "sqs:DeleteMessage",
        "sqs:GetQueueAttributes",
        "sqs:ChangeMessageVisibility",
      ]
      Resource = aws_sqs_queue.this.arn
    }]
  })
}

# ── DLQ alarm ───────────────────────────────────────────────────────────────────
#
# Any message landing in the DLQ means the consumer failed max_receive_count times.
# Alert immediately — these are messages your app could not process.

resource "aws_cloudwatch_metric_alarm" "dlq_depth" {
  alarm_name          = "${var.name}-dlq-not-empty"
  alarm_description   = "Messages in ${var.name} DLQ — consumer is failing to process."
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "ApproximateNumberOfMessagesVisible"
  namespace           = "AWS/SQS"
  period              = 60
  statistic           = "Sum"
  threshold           = 0

  dimensions = {
    QueueName = aws_sqs_queue.dlq.name
  }

  alarm_actions = var.alarm_topic_arn != null ? [var.alarm_topic_arn] : []
  ok_actions    = var.alarm_topic_arn != null ? [var.alarm_topic_arn] : []
}
