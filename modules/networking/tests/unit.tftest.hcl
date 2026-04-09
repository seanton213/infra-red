##
## modules/networking/tests/unit.tftest.hcl
##
## Usage: cd modules/networking && terraform init -backend=false && terraform test
##

mock_provider "aws" {}

variables {
  name     = "test-net"
  vpc_cidr = "10.0.0.0/16"
  subnet_pairs = {
    "us-east-1a" = { public_cidr = "10.0.0.0/24", private_cidr = "10.0.10.0/24" }
    "us-east-1b" = { public_cidr = "10.0.1.0/24", private_cidr = "10.0.11.0/24" }
  }
}

run "vpc_config" {
  command = apply

  assert {
    condition     = aws_vpc.this.cidr_block == "10.0.0.0/16"
    error_message = "VPC CIDR must match input."
  }

  assert {
    condition     = aws_vpc.this.enable_dns_hostnames == true
    error_message = "DNS hostnames must be enabled (required for ECS service discovery)."
  }

  assert {
    condition     = aws_vpc.this.enable_dns_support == true
    error_message = "DNS support must be enabled."
  }
}

run "subnet_count_matches_az_pairs" {
  command = apply

  # 2 AZs × 2 tiers (public + private) = 4 subnets
  assert {
    condition     = length(aws_subnet.this) == 4
    error_message = "Expected 4 subnets for 2 AZ pairs."
  }
}

run "single_nat_when_ha_false" {
  command = apply

  variables {
    ha_nat = false
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 1
    error_message = "ha_nat = false must create exactly one shared NAT gateway."
  }

  assert {
    condition     = length(aws_eip.nat) == 1
    error_message = "ha_nat = false must allocate exactly one Elastic IP."
  }
}

run "ha_nat_one_per_az" {
  command = apply

  variables {
    ha_nat = true
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 2
    error_message = "ha_nat = true must create one NAT gateway per AZ."
  }

  assert {
    condition     = length(aws_route_table.private) == 2
    error_message = "ha_nat = true must create one private route table per AZ."
  }
}

run "single_public_route_table" {
  command = apply

  # All public subnets share one route table pointing to the IGW.
  # Verify by checking that every public association points to the same table.
  assert {
    condition     = length(toset([for a in aws_route_table_association.public : a.route_table_id])) == 1
    error_message = "Expected all public subnets to share a single route table."
  }
}
