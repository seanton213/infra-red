##
## environments/dev/main.tf
##
## Dev environment: single-AZ, minimal sizing, no HA.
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
      Environment = "dev"
      ManagedBy   = "terraform"
    }
  }
}

locals {
  name = "${var.project}-dev"
}

# ── Networking ─────────────────────────────────────────────────────────────────

module "networking" {
  source = "../../modules/networking"

  name     = local.name
  vpc_cidr = "10.0.0.0/16"

  # Two AZs — ALBs require subnets in at least two AZs (AWS hard requirement).
  # ha_nat = false keeps a single shared NAT gateway in us-east-1a; the us-east-1b
  # private subnet routes through it. Subnets are free; cross-AZ NAT traffic in
  # dev is negligible.
  subnet_pairs = {
    "us-east-1a" = {
      public_cidr  = "10.0.0.0/24"
      private_cidr = "10.0.10.0/24"
    }
    "us-east-1b" = {
      public_cidr  = "10.0.1.0/24"
      private_cidr = "10.0.11.0/24"
    }
  }

  ha_nat = false
}

# ── ECS cluster ────────────────────────────────────────────────────────────────

resource "aws_ecs_cluster" "this" {
  name = local.name

  setting {
    name  = "containerInsights"
    value = "disabled" # save cost in dev
  }
}

# ── ECR ────────────────────────────────────────────────────────────────────────
# One repository per service. Image tags are immutable — pushes must use a new tag.

module "ecr" {
  for_each = var.services
  source   = "../../modules/ecr"

  name = "${var.project}/${each.key}"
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

  # Shared infrastructure endpoints injected into every service.
  # Each service uses what it needs and ignores the rest.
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

  # Grant the worker service permission to consume from its queue.
  # For other services, task_policy_arns is empty and this has no effect.
  task_policy_arns = each.key == "worker" ? [module.worker_queue.consumer_policy_arn] : []
}

# ── Aurora Limitless ────────────────────────────────────────────────────────────

module "aurora" {
  source = "../../modules/aurora"

  identifier  = local.name
  project     = var.project
  environment = "dev"

  vpc_id             = module.networking.vpc_id
  private_subnet_ids = module.networking.private_subnet_ids

  allowed_security_group_ids = [
    for svc in module.services : svc.security_group_id
  ]

  # Dev: no standby per shard, minimal ACU floor to keep costs low.
  min_acu            = 2
  max_acu            = 16
  compute_redundancy = 0

  deletion_protection = false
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

  # Dev: small ceiling, no snapshots.
  max_data_storage_gb     = 1
  max_ecpu_per_second     = 500
  snapshot_retention_days = 0
}

# ── SQS worker queue ───────────────────────────────────────────────────────────

module "worker_queue" {
  source = "../../modules/sqs"

  name = "${local.name}-worker"

  # Dev: short retention, no alarm notification target.
  message_retention_seconds = 86400 # 1 day
}
