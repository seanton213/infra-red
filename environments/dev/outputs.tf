output "alb_dns_name" {
  description = "Point your DNS CNAME here."
  value       = module.alb.alb_dns_name
}

output "service_log_groups" {
  description = "CloudWatch log group per service."
  value       = { for k, svc in module.services : k => svc.log_group_name }
}

output "db_endpoint" {
  value = module.rds.endpoint
}
