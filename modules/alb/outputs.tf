output "alb_arn" {
  value = aws_lb.this.arn
}

output "alb_dns_name" {
  value = aws_lb.this.dns_name
}

output "alb_zone_id" {
  value = aws_lb.this.zone_id
}

output "https_listener_arn" {
  description = "ARN of the HTTPS listener. Attach aws_lb_listener_rule resources here."
  value       = aws_lb_listener.https.arn
}

output "security_group_id" {
  description = "ALB security group — grant ingress from this in ECS task SGs."
  value       = aws_security_group.alb.id
}
