output "endpoint" {
  description = "Redis primary endpoint address. Inject as REDIS_ENDPOINT env var in app services."
  value       = aws_elasticache_serverless_cache.this.endpoint[0].address
}

output "reader_endpoint" {
  description = "Redis reader endpoint. Use for read-heavy cache operations to reduce primary load."
  value       = aws_elasticache_serverless_cache.this.reader_endpoint[0].address
}

output "port" {
  value = aws_elasticache_serverless_cache.this.endpoint[0].port
}

output "security_group_id" {
  value = aws_security_group.this.id
}
