output "repository_url" {
  description = "Full ECR URI including registry host. Use as the image value in ECS task definitions."
  value       = aws_ecr_repository.this.repository_url
}

output "repository_arn" {
  value = aws_ecr_repository.this.arn
}
