output "alb_dns_name" {
  value = module.alb.alb_dns_name
}

output "service_log_groups" {
  value = { for k, svc in module.services : k => svc.log_group_name }
}

output "db_endpoint" {
  value = module.rds.endpoint
}
