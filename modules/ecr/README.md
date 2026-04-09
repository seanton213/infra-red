# module: ecr

ECR repository for a single service image. One call per service — use `for_each` in the environment to create one per entry in `var.services`.

## What it creates

- `aws_ecr_repository` — immutable tags, scan on push, AES-256 encryption
- `aws_ecr_lifecycle_policy` — expires untagged images after 1 day; retains last `max_tagged_images` tagged releases

## Why immutable tags

Mutable tags (`latest`) allow silent overwrites — a rollback might deploy the wrong image if the tag was re-pushed. Immutable tags force a new tag per release, making every deployed version auditable and rollback unambiguous.

## Inputs

| Variable | Type | Default | Description |
|---|---|---|---|
| `name` | string | — | Repository name. Use `{project}/{service}` for namespacing (e.g. `exemplar/api`) |
| `max_tagged_images` | number | `10` | Tagged images to retain; older ones are expired |

## Outputs

| Output | Description |
|---|---|
| `repository_url` | Full ECR URI — use as the `image` value in ECS task definitions |
| `repository_arn` | Repository ARN |

## Usage

```hcl
module "ecr" {
  for_each = var.services
  source   = "../../modules/ecr"

  name              = "${var.project}/${each.key}"
  max_tagged_images = 10
}

# Reference in a service:
image = module.ecr["api"].repository_url
```

## Lifecycle policy

```
Priority 1: Untagged images → expire after 1 day
Priority 2: Tagged images   → keep last N, expire oldest beyond that
```

CI builds that fail mid-push leave untagged layers. Rule 1 cleans those up automatically. Rule 2 bounds total storage by capping the release history.
