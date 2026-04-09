# module: ecs-service

Reusable Fargate service. One call = one ECS service with its own task definition, IAM roles, security group, ALB target group, listener rule, log group, and optional autoscaling.

## What it creates

- `aws_cloudwatch_log_group` — `/ecs/{cluster}-{name}`
- `aws_iam_role` (execution) — lets ECS pull images and read SSM secrets; `AmazonECSTaskExecutionRolePolicy` + inline SSM policy when `secret_arns` is set
- `aws_iam_role` (task) — attached to the running container; caller-supplied `task_policy_arns` are attached here
- `aws_security_group` — ingress from ALB SG on `container_port`, unrestricted egress
- `aws_ecs_task_definition` — Fargate, `awsvpc` network mode, supports sidecars and volumes
- `aws_lb_target_group` + `aws_lb_listener_rule` — path-pattern rule on the HTTPS listener
- `aws_ecs_service` — rolling deploy (100% min / 200% max), ignores task definition and desired count changes from outside Terraform
- `aws_appautoscaling_target` + `aws_appautoscaling_policy` — CPU target tracking, created only when `autoscaling` is set

## Inputs

| Variable | Type | Default | Description |
|---|---|---|---|
| `name` | string | — | Service name (`api`, `worker`, …) |
| `cluster_name` | string | — | ECS cluster to register with |
| `vpc_id` | string | — | VPC ID |
| `private_subnet_ids` | list(string) | — | Subnets for task ENIs |
| `alb_security_group_id` | string | — | ALB SG — granted ingress to tasks |
| `https_listener_arn` | string | — | ALB HTTPS listener to attach the rule to |
| `image` | string | — | Docker image URI including tag |
| `cpu` | number | `256` | Fargate CPU units |
| `memory` | number | `512` | Fargate memory MiB |
| `container_port` | number | `8080` | Port the container listens on |
| `desired_count` | number | `1` | Initial task count (ignored after first apply) |
| `environment` | map(string) | `{}` | Plain-text env vars |
| `secret_arns` | map(string) | `{}` | `ENV_VAR => SSM parameter ARN` — injected as secrets |
| `task_policy_arns` | list(string) | `[]` | Extra IAM policies attached to the task role (e.g. SQS consumer policy) |
| `sidecars` | any | `[]` | Additional container definitions (Datadog agent, OTEL collector, etc.) |
| `volumes` | list(object) | `[]` | EFS or bind-mount volumes |
| `health_check` | object | `null` | Container health check; `null` disables |
| `health_check_path` | string | `/health` | ALB target group health check path |
| `path_patterns` | list(string) | `["/*"]` | ALB listener rule path patterns |
| `listener_rule_priority` | number | `100` | Rule evaluation order (lower = first) |
| `log_retention_days` | number | `30` | CloudWatch log retention |
| `autoscaling` | object | `null` | `{ min_capacity, max_capacity, target_cpu_percent }` |

## Outputs

| Output | Description |
|---|---|
| `service_name` | ECS service name |
| `task_role_arn` | Task IAM role ARN — attach additional policies here if needed outside the module |
| `security_group_id` | Task SG — grant ingress from this in downstream modules (Aurora, ElastiCache) |
| `log_group_name` | CloudWatch log group name |

## IAM pattern

Two roles are created per service:

- **Execution role** — used by the ECS agent to start the task. Reads SSM secrets, pulls images from ECR. Never seen by the application code.
- **Task role** — assumed by the running container. Attach `task_policy_arns` for any AWS API access the app needs (S3, SQS, DynamoDB, etc.).

## Passing SQS access to the worker

```hcl
module "services" {
  for_each = var.services
  ...
  task_policy_arns = each.key == "worker" ? [module.worker_queue.consumer_policy_arn] : []
}
```
