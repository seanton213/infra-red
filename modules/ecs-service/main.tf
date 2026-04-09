##
## modules/ecs-service/main.tf
##
## Reusable ECS Fargate service. Handles:
##   - Task definition (supports multiple sidecar containers via var.sidecars)
##   - Service with optional autoscaling
##   - ALB target group + listener rule
##   - IAM roles (execution + task)
##   - Security group
##   - CloudWatch log group
##

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

locals {
  full_name = "${var.cluster_name}-${var.name}"

  # Merge user-supplied secrets (SSM paths) into the container env.
  secrets = [
    for k, ssm_arn in var.secret_arns : {
      name      = k
      valueFrom = ssm_arn
    }
  ]

  # All container definitions: main app + any sidecars.
  container_definitions = concat(
    [
      {
        name         = var.name
        image        = var.image
        essential    = true
        portMappings = [{ containerPort = var.container_port, protocol = "tcp" }]
        environment  = [for k, v in var.environment : { name = k, value = v }]
        secrets      = local.secrets
        logConfiguration = {
          logDriver = "awslogs"
          options = {
            awslogs-group         = aws_cloudwatch_log_group.this.name
            awslogs-region        = data.aws_region.current.name
            awslogs-stream-prefix = var.name
          }
        }
        healthCheck = var.health_check != null ? {
          command     = ["CMD-SHELL", var.health_check.command]
          interval    = var.health_check.interval
          timeout     = var.health_check.timeout
          retries     = var.health_check.retries
          startPeriod = var.health_check.start_period
        } : null
      }
    ],
    var.sidecars
  )
}

data "aws_region" "current" {}

# ── CloudWatch log group ───────────────────────────────────────────────────────

resource "aws_cloudwatch_log_group" "this" {
  name              = "/ecs/${local.full_name}"
  retention_in_days = var.log_retention_days
}

# ── IAM ────────────────────────────────────────────────────────────────────────

data "aws_iam_policy_document" "assume_ecs" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "execution" {
  name               = "${local.full_name}-execution"
  assume_role_policy = data.aws_iam_policy_document.assume_ecs.json
}

resource "aws_iam_role_policy_attachment" "execution_managed" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# Allow reading the SSM secrets passed in via var.secret_arns.
resource "aws_iam_role_policy" "execution_ssm" {
  count = length(var.secret_arns) > 0 ? 1 : 0

  name = "ssm-secrets"
  role = aws_iam_role.execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["ssm:GetParameters", "secretsmanager:GetSecretValue"]
      Resource = values(var.secret_arns)
    }]
  })
}

resource "aws_iam_role" "task" {
  name               = "${local.full_name}-task"
  assume_role_policy = data.aws_iam_policy_document.assume_ecs.json
}

# Attach caller-supplied additional policies to the task role.
resource "aws_iam_role_policy_attachment" "task_extra" {
  for_each = toset(var.task_policy_arns)

  role       = aws_iam_role.task.name
  policy_arn = each.value
}

# ── Security group ─────────────────────────────────────────────────────────────

resource "aws_security_group" "this" {
  name        = local.full_name
  description = "ECS tasks for ${local.full_name}"
  vpc_id      = var.vpc_id

  ingress {
    description     = "ALB"
    from_port       = var.container_port
    to_port         = var.container_port
    protocol        = "tcp"
    security_groups = [var.alb_security_group_id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = local.full_name }
}

# ── Task definition ────────────────────────────────────────────────────────────

resource "aws_ecs_task_definition" "this" {
  family                   = local.full_name
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = var.cpu
  memory                   = var.memory
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn

  container_definitions = jsonencode(local.container_definitions)

  dynamic "volume" {
    for_each = var.volumes
    content {
      name = volume.value.name
    }
  }
}

# ── ALB target group + listener rule ──────────────────────────────────────────

resource "aws_lb_target_group" "this" {
  name        = local.full_name
  port        = var.container_port
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "ip"

  health_check {
    path                = var.health_check_path
    healthy_threshold   = 2
    unhealthy_threshold = 3
    interval            = 30
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_lb_listener_rule" "this" {
  listener_arn = var.https_listener_arn
  priority     = var.listener_rule_priority

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this.arn
  }

  condition {
    path_pattern {
      values = var.path_patterns
    }
  }
}

# ── ECS service ────────────────────────────────────────────────────────────────

resource "aws_ecs_service" "this" {
  name            = var.name
  cluster         = var.cluster_name
  task_definition = aws_ecs_task_definition.this.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = var.private_subnet_ids
    security_groups  = [aws_security_group.this.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.this.arn
    container_name   = var.name
    container_port   = var.container_port
  }

  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  # Ignore task definition changes driven by external deploy pipelines
  # (e.g., CI pushing a new image tag). Terraform manages infrastructure,
  # not the image tag on every deploy.
  lifecycle {
    ignore_changes = [task_definition, desired_count]
  }

  depends_on = [aws_lb_listener_rule.this]
}

# ── Autoscaling ────────────────────────────────────────────────────────────────

resource "aws_appautoscaling_target" "this" {
  count = var.autoscaling != null ? 1 : 0

  max_capacity       = var.autoscaling.max_capacity
  min_capacity       = var.autoscaling.min_capacity
  resource_id        = "service/${var.cluster_name}/${var.name}"
  scalable_dimension = "ecs:service:DesiredCount"
  service_namespace  = "ecs"

  depends_on = [aws_ecs_service.this]
}

resource "aws_appautoscaling_policy" "cpu" {
  count = var.autoscaling != null ? 1 : 0

  name               = "${local.full_name}-cpu"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.this[0].resource_id
  scalable_dimension = aws_appautoscaling_target.this[0].scalable_dimension
  service_namespace  = aws_appautoscaling_target.this[0].service_namespace

  target_tracking_scaling_policy_configuration {
    target_value       = var.autoscaling.target_cpu_percent
    scale_in_cooldown  = 300
    scale_out_cooldown = 60

    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageCPUUtilization"
    }
  }
}
