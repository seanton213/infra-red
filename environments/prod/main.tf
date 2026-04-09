##
## environments/prod/main.tf
##
## Prod environment: multi-AZ, HA NAT, autoscaling, deletion protection.
## Structurally identical to dev — only the tfvars and sizing differ.
##

terraform {
  required_version = ">= 1.7"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.56"
    }
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project     = var.project
      Environment = "prod"
      ManagedBy   = "terraform"
    }
  }
}

locals {
  name = "${var.project}-prod"
}

module "networking" {
  source = "../../modules/networking"

  name     = local.name
  vpc_cidr = "10.1.0.0/16"

  subnet_pairs = {
    "us-east-1a" = {
      public_cidr  = "10.1.0.0/24"
      private_cidr = "10.1.10.0/24"
    }
    "us-east-1b" = {
      public_cidr  = "10.1.1.0/24"
      private_cidr = "10.1.11.0/24"
    }
    "us-east-1c" = {
      public_cidr  = "10.1.2.0/24"
      private_cidr = "10.1.12.0/24"
    }
  }

  ha_nat = true
}

resource "aws_ecs_cluster" "this" {
  name = local.name

  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

# ── ECR ────────────────────────────────────────────────────────────────────────

module "ecr" {
  for_each = var.services
  source   = "../../modules/ecr"

  name              = "${var.project}/${each.key}"
  max_tagged_images = 20 # keep more releases in prod for rollback headroom
}

# ── ALB ────────────────────────────────────────────────────────────────────────

module "alb" {
  source = "../../modules/alb"

  name              = local.name
  vpc_id            = module.networking.vpc_id
  public_subnet_ids = module.networking.public_subnet_ids
  certificate_arn   = var.certificate_arn
}

# ── Services ───────────────────────────────────────────────────────────────────

module "services" {
  for_each = var.services
  source   = "../../modules/ecs-service"

  name         = each.key
  cluster_name = aws_ecs_cluster.this.name
  vpc_id       = module.networking.vpc_id

  private_subnet_ids    = module.networking.private_subnet_ids
  alb_security_group_id = module.alb.security_group_id
  https_listener_arn    = module.alb.https_listener_arn

  image          = each.value.image
  cpu            = each.value.cpu
  memory         = each.value.memory
  container_port = each.value.container_port
  desired_count  = each.value.desired_count
  path_patterns  = each.value.path_patterns

  listener_rule_priority = each.value.listener_rule_priority

  environment = merge(each.value.environment, {
    DB_HOST        = module.aurora.endpoint
    DB_PORT        = tostring(module.aurora.port)
    DB_NAME        = module.aurora.db_name
    DB_USER        = module.aurora.username
    REDIS_ENDPOINT = module.cache.endpoint
    REDIS_PORT     = tostring(module.cache.port)
    QUEUE_URL      = module.worker_queue.queue_url
  })

  secret_arns = {
    DB_PASSWORD = module.aurora.password_ssm_arn
  }

  task_policy_arns = each.key == "worker" ? [module.worker_queue.consumer_policy_arn] : []

  autoscaling = each.value.autoscaling
}

# ── Aurora Limitless ────────────────────────────────────────────────────────────

module "aurora" {
  source = "../../modules/aurora"

  identifier  = local.name
  project     = var.project
  environment = "prod"

  vpc_id             = module.networking.vpc_id
  private_subnet_ids = module.networking.private_subnet_ids

  allowed_security_group_ids = [
    for svc in module.services : svc.security_group_id
  ]

  min_acu            = 4
  max_acu            = 64
  compute_redundancy = 1

  deletion_protection   = true
  backup_retention_days = 30
}

# ── ElastiCache Serverless ──────────────────────────────────────────────────────

module "cache" {
  source = "../../modules/elasticache"

  name               = local.name
  vpc_id             = module.networking.vpc_id
  private_subnet_ids = module.networking.private_subnet_ids

  allowed_security_group_ids = [
    for svc in module.services : svc.security_group_id
  ]

  max_data_storage_gb     = 20
  max_ecpu_per_second     = 5000
  snapshot_retention_days = 3
}

# ── SQS worker queue ───────────────────────────────────────────────────────────

module "worker_queue" {
  source = "../../modules/sqs"

  name            = "${local.name}-worker"
  alarm_topic_arn = var.alarm_topic_arn
}
