output "vpc_id" {
  description = "VPC ID."
  value       = aws_vpc.this.id
}

output "public_subnet_ids" {
  description = "IDs of all public subnets."
  value       = local.public_subnet_ids
}

output "private_subnet_ids" {
  description = "IDs of all private subnets."
  value       = local.private_subnet_ids
}

output "vpc_cidr" {
  value = aws_vpc.this.cidr_block
}
