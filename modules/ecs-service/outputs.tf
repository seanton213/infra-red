output "service_name" {
  value = aws_ecs_service.this.name
}

output "task_role_arn" {
  value = aws_iam_role.task.arn
}

output "security_group_id" {
  value = aws_security_group.this.id
}

output "log_group_name" {
  value = aws_cloudwatch_log_group.this.name
}

# ── Moved block example ────────────────────────────────────────────────────────
# If this module previously used `aws_ecs_service.app` as the resource name,
# declare a moved block here so existing state is migrated without a destroy/recreate.
#
# moved {
#   from = aws_ecs_service.app
#   to   = aws_ecs_service.this
# }
