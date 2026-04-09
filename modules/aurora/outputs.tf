output "endpoint" {
  description = "Shard group endpoint. All app traffic (reads and writes) goes here — Aurora routes internally."
  value       = aws_rds_shard_group.this.endpoint
}

output "port" {
  value = 5432 # Aurora PostgreSQL always listens on 5432
}

output "db_name" {
  value = aws_rds_cluster.this.database_name
}

output "username" {
  value = aws_rds_cluster.this.master_username
}

output "password_ssm_arn" {
  description = "SSM parameter ARN for the DB password. Pass to ecs-service var.secret_arns."
  value       = aws_ssm_parameter.db_password.arn
}

output "security_group_id" {
  value = aws_security_group.this.id
}
