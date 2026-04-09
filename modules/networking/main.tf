##
## modules/networking/main.tf
##
## Creates a VPC with a configurable number of public + private subnet pairs,
## one NAT gateway (or one-per-AZ for HA), and all necessary route tables.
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
  # Build a flat map of { "us-east-1a-public" => { az, tier, cidr } } so we
  # can use for_each everywhere and get stable resource addresses.
  subnet_configs = merge([
    for az, pair in var.subnet_pairs : {
      "${az}-public" = {
        az   = az
        tier = "public"
        cidr = pair.public_cidr
      }
      "${az}-private" = {
        az   = az
        tier = "private"
        cidr = pair.private_cidr
      }
    }
  ]...)

  public_subnet_ids  = [for k, s in aws_subnet.this : s.id if endswith(k, "-public")]
  private_subnet_ids = [for k, s in aws_subnet.this : s.id if endswith(k, "-private")]

  # One NAT per AZ when ha_nat=true, otherwise a single NAT in the first AZ.
  nat_azs = var.ha_nat ? keys(var.subnet_pairs) : [keys(var.subnet_pairs)[0]]
}

# ── VPC ────────────────────────────────────────────────────────────────────────

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = { Name = var.name }
}

# ── Subnets ────────────────────────────────────────────────────────────────────

resource "aws_subnet" "this" {
  for_each = local.subnet_configs

  vpc_id                  = aws_vpc.this.id
  cidr_block              = each.value.cidr
  availability_zone       = each.value.az
  map_public_ip_on_launch = each.value.tier == "public"

  tags = {
    Name = "${var.name}-${each.key}"
    Tier = each.value.tier
  }
}

# ── Internet gateway ───────────────────────────────────────────────────────────

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = var.name }
}

# ── Elastic IPs + NAT gateways ─────────────────────────────────────────────────

resource "aws_eip" "nat" {
  for_each = toset(local.nat_azs)
  domain   = "vpc"
  tags     = { Name = "${var.name}-nat-${each.key}" }
}

resource "aws_nat_gateway" "this" {
  for_each = toset(local.nat_azs)

  allocation_id = aws_eip.nat[each.key].id
  subnet_id     = aws_subnet.this["${each.key}-public"].id

  tags = { Name = "${var.name}-${each.key}" }

  depends_on = [aws_internet_gateway.this]
}

# ── Route tables ───────────────────────────────────────────────────────────────

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-public" }
}

resource "aws_route" "public_igw" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this.id
}

resource "aws_route_table_association" "public" {
  for_each = { for k, s in aws_subnet.this : k => s if endswith(k, "-public") }

  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

# One private route table per NAT (one-per-AZ when ha_nat=true).
resource "aws_route_table" "private" {
  for_each = toset(local.nat_azs)

  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-private-${each.key}" }
}

resource "aws_route" "private_nat" {
  for_each = toset(local.nat_azs)

  route_table_id         = aws_route_table.private[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.this[each.key].id
}

resource "aws_route_table_association" "private" {
  for_each = { for k, s in aws_subnet.this : k => s if endswith(k, "-private") }

  subnet_id = each.value.id
  # Route to the NAT in the same AZ, or the single NAT if !ha_nat.
  route_table_id = aws_route_table.private[
    var.ha_nat ? each.value.availability_zone : local.nat_azs[0]
  ].id
}
