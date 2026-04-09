##
## modules/alb/tests/unit.tftest.hcl
##
## Usage: cd modules/alb && terraform init -backend=false && terraform test
##

mock_provider "aws" {
  mock_resource "aws_lb" {
    defaults = {
      arn = "arn:aws:elasticloadbalancing:us-east-1:000000000000:loadbalancer/app/test-alb/abcdef1234567890"
    }
  }
}

variables {
  name              = "test-alb"
  vpc_id            = "vpc-00000000000000001"
  public_subnet_ids = ["subnet-00000000000000001", "subnet-00000000000000002"]
  certificate_arn   = "arn:aws:acm:us-east-1:000000000000:certificate/test"
}

run "alb_is_internet_facing" {
  command = apply

  assert {
    condition     = aws_lb.this.load_balancer_type == "application"
    error_message = "Must be an application load balancer."
  }

  assert {
    condition     = aws_lb.this.internal == false
    error_message = "ALB must be internet-facing."
  }
}

run "http_listener_redirects_to_https" {
  command = apply

  assert {
    condition     = aws_lb_listener.http.port == 80
    error_message = "HTTP listener must be on port 80."
  }

  assert {
    condition     = aws_lb_listener.http.default_action[0].type == "redirect"
    error_message = "HTTP listener must redirect (not forward or fixed-response)."
  }

  assert {
    condition     = aws_lb_listener.http.default_action[0].redirect[0].status_code == "HTTP_301"
    error_message = "HTTP redirect must be 301 (permanent)."
  }

  assert {
    condition     = aws_lb_listener.http.default_action[0].redirect[0].port == "443"
    error_message = "HTTP redirect must target port 443."
  }
}

run "https_listener_tls_policy" {
  command = apply

  assert {
    condition     = aws_lb_listener.https.port == 443
    error_message = "HTTPS listener must be on port 443."
  }

  assert {
    condition     = aws_lb_listener.https.ssl_policy == "ELBSecurityPolicy-TLS13-1-2-2021-06"
    error_message = "HTTPS listener must enforce TLS 1.3/1.2 policy."
  }

  # Default action returns 404 — services register their own listener rules.
  assert {
    condition     = aws_lb_listener.https.default_action[0].type == "fixed-response"
    error_message = "HTTPS default action must be fixed-response (404 catch-all)."
  }
}

run "security_group_allows_http_and_https" {
  command = apply

  assert {
    condition = length([
      for r in aws_security_group.alb.ingress : r
      if r.from_port == 80
    ]) == 1
    error_message = "Security group must allow inbound HTTP (port 80)."
  }

  assert {
    condition = length([
      for r in aws_security_group.alb.ingress : r
      if r.from_port == 443
    ]) == 1
    error_message = "Security group must allow inbound HTTPS (port 443)."
  }
}
