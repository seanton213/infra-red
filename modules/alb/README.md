# module: alb

Application Load Balancer with an HTTP → HTTPS redirect listener and one HTTPS listener. Services register their own listener rules against the HTTPS listener ARN output.

## What it creates

- `aws_security_group` — allows inbound 80 and 443 from `0.0.0.0/0`, unrestricted egress
- `aws_lb` — internet-facing ALB across the provided public subnets
- `aws_lb_listener` (HTTP:80) — 301 redirect to HTTPS
- `aws_lb_listener` (HTTPS:443) — TLS 1.2/1.3 (`ELBSecurityPolicy-TLS13-1-2-2021-06`), default 404 fixed response

## Inputs

| Variable | Type | Default | Description |
|---|---|---|---|
| `name` | string | — | Name prefix |
| `vpc_id` | string | — | VPC to deploy into |
| `public_subnet_ids` | list(string) | — | Public subnets for the ALB (minimum 2 for HA) |
| `certificate_arn` | string | — | ACM certificate ARN for the HTTPS listener |
| `access_logs_bucket` | string | `null` | S3 bucket for ALB access logs; omit to disable |

## Outputs

| Output | Description |
|---|---|
| `alb_arn` | ALB ARN |
| `alb_dns_name` | DNS name to point Route 53 at |
| `alb_zone_id` | Hosted zone ID for alias records |
| `https_listener_arn` | Pass to `ecs-service` to attach listener rules |
| `security_group_id` | Pass to `ecs-service` so tasks allow ingress from the ALB |

## How services attach

Each `ecs-service` module call receives `https_listener_arn` and creates its own `aws_lb_listener_rule` with a path pattern and priority. The ALB evaluates rules lowest-priority-number first; unmatched requests return the 404 default.

```
ALB :443
 ├── rule priority 10  /api/*    → api target group
 ├── rule priority 20  /internal/* → worker target group
 └── default           404
```
