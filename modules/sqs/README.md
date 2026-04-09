# module: sqs

SQS queue with a dead-letter queue (DLQ), a consumer IAM policy, and a CloudWatch alarm on DLQ depth.

## What it creates

- `aws_sqs_queue` (main) — SSE-encrypted, configurable visibility timeout and retention
- `aws_sqs_queue` (DLQ) — receives messages that fail `max_receive_count` times; 14-day retention for inspection
- `aws_sqs_queue_redrive_allow_policy` — limits which queues can send to the DLQ
- `aws_iam_policy` (consumer) — grants `ReceiveMessage`, `DeleteMessage`, `GetQueueAttributes`, `ChangeMessageVisibility` on the main queue
- `aws_cloudwatch_metric_alarm` — fires when DLQ depth > 0 (any message in the DLQ means the consumer is failing)

## Pattern

```
Producer → [main queue] → Consumer (ECS worker)
                              ↓ (after max_receive_count failures)
                          [DLQ] → CloudWatch alarm → SNS → PagerDuty/Slack
```

## Inputs

| Variable | Type | Default | Description |
|---|---|---|---|
| `name` | string | — | Queue name. DLQ is named `{name}-dlq` |
| `visibility_timeout_seconds` | number | `30` | How long a received message is hidden. Set ≥ max task processing time |
| `message_retention_seconds` | number | `345600` | 4 days. Messages are deleted after this regardless of consumption |
| `max_receive_count` | number | `3` | Failed delivery attempts before moving to DLQ |
| `alarm_topic_arn` | string | `null` | SNS topic for DLQ alarm notifications. `null` = alarm created but no action |

## Outputs

| Output | Description |
|---|---|
| `queue_url` | Main queue URL — inject as `QUEUE_URL` env var in the consumer service |
| `queue_arn` | Main queue ARN |
| `dlq_url` | DLQ URL |
| `dlq_arn` | DLQ ARN |
| `consumer_policy_arn` | Pass to `ecs-service` `task_policy_arns` to grant the worker consume access |

## Granting access to the worker

```hcl
module "services" {
  for_each = var.services
  ...
  task_policy_arns = each.key == "worker" ? [module.worker_queue.consumer_policy_arn] : []
  environment = merge(each.value.environment, {
    QUEUE_URL = module.worker_queue.queue_url
  })
}
```

## Setting `visibility_timeout_seconds`

If the consumer takes 45 seconds to process a message, set `visibility_timeout_seconds = 60` (add headroom). If the timeout expires before the consumer calls `DeleteMessage`, SQS makes the message visible again and another consumer may process it — leading to duplicate processing.
