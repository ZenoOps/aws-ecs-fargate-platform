resource "aws_security_group" "load_balancer" {
  name   = "${var.name}-signoz-alb"
  vpc_id = var.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "load_balancer" {
  for_each = {
    for pair in setproduct(var.signoz_ui_allowed_cidrs, ["80", "443"]) : "${pair[0]}-${pair[1]}" => pair
  }
  security_group_id = aws_security_group.load_balancer.id
  ip_protocol       = "tcp"
  from_port         = tonumber(each.value[1])
  to_port           = tonumber(each.value[1])
  cidr_ipv4         = each.value[0]
}

resource "aws_vpc_security_group_egress_rule" "load_balancer" {
  security_group_id            = aws_security_group.load_balancer.id
  ip_protocol                  = "tcp"
  from_port                    = 8080
  to_port                      = 8080
  referenced_security_group_id = aws_security_group.signoz.id
}

resource "aws_lb" "signoz" {
  name                       = "${var.name}-signoz"
  load_balancer_type         = "application"
  internal                   = false
  subnets                    = var.public_subnet_ids
  security_groups            = [aws_security_group.load_balancer.id]
  drop_invalid_header_fields = true
  enable_deletion_protection = var.data_deletion_protection
  access_logs {
    bucket  = var.access_logs_bucket
    prefix  = "signoz"
    enabled = true
  }
  lifecycle {
    precondition {
      condition     = length(var.public_subnet_ids) >= 2
      error_message = "An ALB needs public subnets in at least two Availability Zones."
    }
  }
}

resource "aws_lb_target_group" "signoz" {
  name        = "${var.name}-signoz"
  port        = 8080
  protocol    = "HTTP"
  target_type = "instance"
  vpc_id      = var.vpc_id
  health_check {
    path                = "/api/v1/health"
    matcher             = "200"
    interval            = 30
    timeout             = 10
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_target_group_attachment" "signoz" {
  target_group_arn = aws_lb_target_group.signoz.arn
  target_id        = aws_instance.signoz.id
  port             = 8080
}

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.signoz.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.certificate_arn
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.signoz.arn
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.signoz.arn
  port              = 80
  protocol          = "HTTP"
  default_action {
    type = "redirect"
    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

resource "aws_route53_record" "signoz" {
  zone_id = var.hosted_zone_id
  name    = var.signoz_domain
  type    = "A"
  alias {
    name                   = aws_lb.signoz.dns_name
    zone_id                = aws_lb.signoz.zone_id
    evaluate_target_health = false
  }
}
