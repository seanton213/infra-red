certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/example"

services = {
  api = {
    image                  = "123456789012.dkr.ecr.us-east-1.amazonaws.com/api:latest"
    cpu                    = 256
    memory                 = 512
    container_port         = 8080
    desired_count          = 1
    path_patterns          = ["/api/*"]
    listener_rule_priority = 10
    environment = {
      LOG_LEVEL = "debug"
      APP_ENV   = "dev"
    }
  }
  worker = {
    image                  = "123456789012.dkr.ecr.us-east-1.amazonaws.com/worker:latest"
    cpu                    = 256
    memory                 = 512
    container_port         = 9090
    desired_count          = 1
    path_patterns          = ["/internal/*"]
    listener_rule_priority = 20
    environment = {
      LOG_LEVEL = "debug"
      APP_ENV   = "dev"
    }
  }
}
