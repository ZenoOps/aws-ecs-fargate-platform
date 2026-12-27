output "api_paths" {
  value = one(one(aws_lb_listener_rule.api.condition).path_pattern).values
}

output "alb_arn_suffix" {
  value = aws_lb.backend.arn_suffix
}

output "backend_blue_target_group_arn" {
  value      = aws_lb_target_group.backend["blue"].arn
  depends_on = [aws_lb_listener_rule.api]
}

output "backend_green_target_group_arn" {
  value      = aws_lb_target_group.backend["green"].arn
  depends_on = [aws_lb_listener_rule.api]
}

output "backend_target_group_arn_suffixes" {
  description = "Blue and green backend target groups; only the live one has targets."
  value       = { for key, group in aws_lb_target_group.backend : key => group.arn_suffix }
}

output "backend_production_listener_rule_arn" {
  value = aws_lb_listener_rule.api.arn
}

output "frontend_blue_target_group_arn" {
  value      = aws_lb_target_group.frontend["blue"].arn
  depends_on = [aws_lb_listener_rule.web]
}

output "frontend_green_target_group_arn" {
  value      = aws_lb_target_group.frontend["green"].arn
  depends_on = [aws_lb_listener_rule.web]
}

output "frontend_target_group_arn_suffixes" {
  description = "Blue and green frontend target groups; only the live one has targets."
  value       = { for key, group in aws_lb_target_group.frontend : key => group.arn_suffix }
}

output "frontend_production_listener_rule_arn" {
  value = aws_lb_listener_rule.web.arn
}

output "web_paths" {
  value = one(one(aws_lb_listener_rule.web.condition).path_pattern).values
}

output "entry_point" {
  description = "How users reach the stack: the ALB with a regional ACM certificate."
  value = {
    https_default_status = one(one(aws_lb_listener.https.default_action).fixed_response).status_code
    http_redirect        = one(one(aws_lb_listener.http.default_action).redirect).protocol
    certificate_arn      = aws_lb_listener.https.certificate_arn
  }
}
