certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/example"

services = {
  api = {
    image                  = "123456789012.dkr.ecr.us-east-1.amazonaws.com/api:latest"
    cpu                    = 512
    memory                 = 1024
    container_port         = 8080
    desired_count          = 2
    path_patterns          = ["/api/*"]
    listener_rule_priority = 10
    environment = {
      LOG_LEVEL = "info"
      APP_ENV   = "prod"
    }
    autoscaling = {
      min_capacity       = 2
      max_capacity       = 10
      target_cpu_percent = 60
    }
  }
  worker = {
    image                  = "123456789012.dkr.ecr.us-east-1.amazonaws.com/worker:latest"
    cpu                    = 512
    memory                 = 1024
    container_port         = 9090
    desired_count          = 2
    path_patterns          = ["/internal/*"]
    listener_rule_priority = 20
    environment = {
      LOG_LEVEL = "info"
      APP_ENV   = "prod"
    }
    autoscaling = {
      min_capacity       = 2
      max_capacity       = 6
      target_cpu_percent = 70
    }
  }
}
