##
## Makefile
##
## Developer workflow targets.
##
## Prerequisites:
##   terraform >= 1.7       (for mock_provider in terraform test)
##   tflocal                (pip install terraform-local)
##   docker + compose       (for MiniStack targets)
##   aws cli                (for local-bootstrap — any version)
##

.PHONY: help test fmt fmt-fix \
        validate-dev validate-prod \
        local-bootstrap local-up local-down local-ready \
        local-plan-dev local-apply-dev local-apply-prod \
        local-plan-prod \
        plan-dev plan-prod

# Default: show help
help:
	@grep -E '^[a-zA-Z_-]+:.*?##' $(MAKEFILE_LIST) | \
	  awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-22s\033[0m %s\n", $$1, $$2}'

# ── Unit tests (mock_provider — no AWS, no Docker) ──────────────────────────────

test: ## Run terraform test for all modules (zero deps, mock providers)
	@echo "==> Testing aurora module"
	cd modules/aurora && terraform init -backend=false && terraform test
	@echo "==> Testing networking module"
	cd modules/networking && terraform init -backend=false && terraform test
	@echo "==> Testing alb module"
	cd modules/alb && terraform init -backend=false && terraform test
	@echo "==> Testing ecs-service module"
	cd modules/ecs-service && terraform init -backend=false && terraform test

# ── Static validation (no AWS) ──────────────────────────────────────────────────

fmt: ## Format all .tf files in place
	terraform fmt -recursive

fmt-check: ## Check formatting without modifying files (for CI)
	terraform fmt -check -recursive

validate-dev: ## Validate dev config syntax (no backend, no real vars needed)
	cd environments/dev && terraform init -backend=false && terraform validate

validate-prod: ## Validate prod config syntax
	cd environments/prod && terraform init -backend=false && terraform validate

# ── MiniStack ───────────────────────────────────────────────────────────────────
# Free, MIT-licensed AWS emulator — no account or auth token needed.
# Covers the full stack: ECS, ALB, RDS (real Postgres), ElastiCache (real Redis),
# SQS, S3, DynamoDB, SSM, IAM, ACM — all 34 services on port 4566.
#
# Typical flow:
#   make local-up          # start MiniStack
#   make local-bootstrap   # create state bucket + lock table inside MiniStack (once)
#   make local-apply-dev   # apply dev — state persists in MiniStack S3

MINISTACK_ENDPOINT = http://localhost:4566
MINISTACK_STATE_BUCKET = exemplar-terraform-state-local
MINISTACK_LOCK_TABLE = exemplar-terraform-locks
AWS_LOCAL = AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test aws \
              --endpoint-url=$(MINISTACK_ENDPOINT) \
              --region us-east-1 \
              --no-cli-pager

local-up: ## Start MiniStack
	docker compose up -d

local-down: ## Stop MiniStack and remove volumes
	docker compose down -v

local-ready: ## Wait for MiniStack to be healthy
	@echo "Waiting for MiniStack..."
	@until curl -sf $(MINISTACK_ENDPOINT)/_ministack/health > /dev/null; do \
	  printf '.'; sleep 2; \
	done
	@echo " ready."

local-bootstrap: local-ready ## Create state bucket + lock table in MiniStack (run once after local-up)
	@echo "==> Creating S3 state bucket in MiniStack"
	@$(AWS_LOCAL) s3 mb s3://$(MINISTACK_STATE_BUCKET) 2>/dev/null || echo "  (already exists)"
	@echo "==> Creating DynamoDB lock table in MiniStack"
	@$(AWS_LOCAL) dynamodb create-table \
	    --table-name $(MINISTACK_LOCK_TABLE) \
	    --attribute-definitions AttributeName=LockID,AttributeType=S \
	    --key-schema AttributeName=LockID,KeyType=HASH \
	    --billing-mode PAY_PER_REQUEST 2>/dev/null || echo "  (already exists)"

# tflocal wraps terraform and redirects all AWS provider + backend calls to
# localhost:4566, so MiniStack handles both resources and state storage.

local-plan-dev: local-ready ## Plan dev against MiniStack (stateless — no bootstrap needed)
	cd environments/dev && \
	  tflocal init -backend=false -reconfigure && \
	  tflocal plan \
	    -var='certificate_arn=arn:aws:acm:us-east-1:000000000000:certificate/local-mock' \
	    -var-file=terraform.tfvars

local-apply-dev: local-ready ## Apply dev to MiniStack with state stored in MiniStack S3
	cd environments/dev && \
	  tflocal init -reconfigure \
	    -backend-config="bucket=$(MINISTACK_STATE_BUCKET)" \
	    -backend-config="dynamodb_table=$(MINISTACK_LOCK_TABLE)" \
	    -backend-config="endpoint=http://localhost:4566" \
	    -backend-config="force_path_style=true" && \
	  tflocal apply -auto-approve \
	    -var='certificate_arn=arn:aws:acm:us-east-1:000000000000:certificate/local-mock' \
	    -var-file=terraform.tfvars

local-plan-prod: local-ready ## Plan prod against MiniStack (stateless)
	cd environments/prod && \
	  tflocal init -backend=false -reconfigure && \
	  tflocal plan \
	    -var='certificate_arn=arn:aws:acm:us-east-1:000000000000:certificate/local-mock' \
	    -var-file=terraform.tfvars

# ── Real AWS (requires credentials + bootstrapped state backend) ────────────────
# These targets require a real AWS account. Run bootstrap/ once first to create
# the S3 state bucket and DynamoDB lock table, then fill in backend.tf.

plan-dev: ## terraform plan against real AWS — dev (read-only)
	cd environments/dev && terraform init && terraform plan -var-file=terraform.tfvars

plan-prod: ## terraform plan against real AWS — prod (read-only)
	cd environments/prod && terraform init && terraform plan -var-file=terraform.tfvars
