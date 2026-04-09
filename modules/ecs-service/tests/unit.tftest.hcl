##
## modules/ecs-service/tests/unit.tftest.hcl
##
## Usage: cd modules/ecs-service && terraform init -backend=false && terraform test
##

mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":{\"Service\":\"ecs-tasks.amazonaws.com\"},\"Action\":\"sts:AssumeRole\"}]}"
    }
  }
  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::000000000000:role/mock-role"
    }
  }
  mock_resource "aws_lb_target_group" {
    defaults = {
      arn = "arn:aws:elasticloadbalancing:us-east-1:000000000000:targetgroup/mock/abcdef1234567890"
    }
  }
}

variables {
  name                  = "api"
  cluster_name          = "test-cluster"
  vpc_id                = "vpc-00000000000000001"
  private_subnet_ids    = ["subnet-00000000000000001", "subnet-00000000000000002"]
  alb_security_group_id = "sg-00000000000000001"
  https_listener_arn    = "arn:aws:elasticloadbalancing:us-east-1:000000000000:listener/app/test/abc/def"
  image                 = "nginx:latest"
}

run "fargate_task_definition" {
  command = apply

  assert {
    condition     = contains(aws_ecs_task_definition.this.requires_compatibilities, "FARGATE")
    error_message = "Task definition must target Fargate."
  }

  assert {
    condition     = aws_ecs_task_definition.this.network_mode == "awsvpc"
    error_message = "Fargate requires awsvpc network mode."
  }
}

run "log_group_naming" {
  command = apply

  assert {
    condition     = aws_cloudwatch_log_group.this.name == "/ecs/test-cluster-api"
    error_message = "Log group must follow /ecs/{cluster}-{name} pattern."
  }
}

run "iam_roles_named_correctly" {
  command = apply

  assert {
    condition     = aws_iam_role.execution.name == "test-cluster-api-execution"
    error_message = "Execution role must be named {cluster}-{name}-execution."
  }

  assert {
    condition     = aws_iam_role.task.name == "test-cluster-api-task"
    error_message = "Task role must be named {cluster}-{name}-task."
  }
}

run "no_autoscaling_by_default" {
  command = apply

  assert {
    condition     = length(aws_appautoscaling_target.this) == 0
    error_message = "Autoscaling must not be created when autoscaling = null."
  }

  assert {
    condition     = length(aws_appautoscaling_policy.cpu) == 0
    error_message = "Autoscaling policy must not be created when autoscaling = null."
  }
}

run "autoscaling_created_when_configured" {
  command = apply

  variables {
    autoscaling = {
      min_capacity       = 2
      max_capacity       = 10
      target_cpu_percent = 60
    }
  }

  assert {
    condition     = length(aws_appautoscaling_target.this) == 1
    error_message = "Autoscaling target must be created when autoscaling is set."
  }

  assert {
    condition     = aws_appautoscaling_target.this[0].min_capacity == 2
    error_message = "Autoscaling min_capacity must match input."
  }

  assert {
    condition     = aws_appautoscaling_target.this[0].max_capacity == 10
    error_message = "Autoscaling max_capacity must match input."
  }
}

run "ssm_policy_only_created_when_secrets_given" {
  command = apply

  # No secret_arns set — inline SSM policy should not be created.
  assert {
    condition     = length(aws_iam_role_policy.execution_ssm) == 0
    error_message = "SSM inline policy must not be created when secret_arns is empty."
  }
}

run "ssm_policy_created_when_secrets_given" {
  command = apply

  variables {
    secret_arns = {
      DB_PASSWORD = "arn:aws:ssm:us-east-1:000000000000:parameter/test/db/password"
    }
  }

  assert {
    condition     = length(aws_iam_role_policy.execution_ssm) == 1
    error_message = "SSM inline policy must be created when secret_arns is non-empty."
  }
}
