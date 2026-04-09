# module: networking

VPC with configurable public/private subnet pairs, an internet gateway, NAT gateway(s), and all route tables.

## What it creates

- `aws_vpc` with DNS hostnames and support enabled
- `aws_subnet` × 2 per AZ (one public, one private), keyed by `{az}-public` / `{az}-private` for stable plan diffs
- `aws_internet_gateway` attached to the VPC
- `aws_eip` + `aws_nat_gateway` — one per AZ when `ha_nat = true`, otherwise a single shared NAT in the first AZ
- `aws_route_table` — one public table (routes to IGW), one private table per NAT (routes to NAT)
- `aws_route_table_association` — each subnet associated with the appropriate route table

## Inputs

| Variable | Type | Default | Description |
|---|---|---|---|
| `name` | string | — | Name prefix for all resources |
| `vpc_cidr` | string | `10.0.0.0/16` | VPC CIDR block |
| `subnet_pairs` | map(object) | — | Map of AZ → `{ public_cidr, private_cidr }` |
| `ha_nat` | bool | `false` | One NAT per AZ when true; single shared NAT when false |

## Outputs

| Output | Description |
|---|---|
| `vpc_id` | VPC ID |
| `public_subnet_ids` | IDs of all public subnets |
| `private_subnet_ids` | IDs of all private subnets |
| `vpc_cidr` | VPC CIDR block |

## Dev vs prod

```hcl
# dev — two AZs (ALB requires at least two), one shared NAT
subnet_pairs = {
  "us-east-1a" = { public_cidr = "10.0.0.0/24", private_cidr = "10.0.10.0/24" }
  "us-east-1b" = { public_cidr = "10.0.1.0/24", private_cidr = "10.0.11.0/24" }
}
ha_nat = false

# prod — three AZs, one NAT per AZ (traffic never crosses AZ boundaries)
subnet_pairs = {
  "us-east-1a" = { public_cidr = "10.1.0.0/24", private_cidr = "10.1.10.0/24" }
  "us-east-1b" = { public_cidr = "10.1.1.0/24", private_cidr = "10.1.11.0/24" }
  "us-east-1c" = { public_cidr = "10.1.2.0/24", private_cidr = "10.1.12.0/24" }
}
ha_nat = true
```

`ha_nat = false` saves ~$32/month per unused NAT. In dev, a single NAT SPOF is acceptable.
