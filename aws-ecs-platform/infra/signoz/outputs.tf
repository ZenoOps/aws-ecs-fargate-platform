output "instance_id" {
  value = aws_instance.signoz.id
}

output "private_ip" {
  value = aws_instance.signoz.private_ip
}

output "public_ip" {
  description = "The SigNoz instance's Elastic IP."
  value       = aws_eip_association.signoz.public_ip
}

output "ami_id" {
  value = aws_instance.signoz.ami
}

output "ui_access" {
  description = "How the SigNoz UI is served: ACM certificate on the ALB, forwarding to port 8080."
  value = {
    certificate_arn = aws_lb_listener.https.certificate_arn
    https_port      = aws_lb_listener.https.port
    ssl_policy      = aws_lb_listener.https.ssl_policy
    target_port     = aws_lb_target_group.signoz.port
    subnet_count    = length(var.public_subnet_ids)
  }
}

output "alb_arn_suffix" {
  value = aws_lb.signoz.arn_suffix
}

output "target_group_arn_suffix" {
  value = aws_lb_target_group.signoz.arn_suffix
}

output "recovery" {
  description = "SigNoz recovery settings: auto-recovery and daily snapshot retention."
  value = {
    auto_recovery   = one(aws_instance.signoz.maintenance_options).auto_recovery
    snapshot_hours  = one(one(one(aws_dlm_lifecycle_policy.signoz.policy_details).schedule).create_rule).interval
    retain_interval = one(one(one(aws_dlm_lifecycle_policy.signoz.policy_details).schedule).retain_rule).interval
    retain_unit     = one(one(one(aws_dlm_lifecycle_policy.signoz.policy_details).schedule).retain_rule).interval_unit
  }
}

output "provisioning_secrets" {
  description = "Secrets scripts/provision_signoz.py reads and writes (ARNs only; values never in state)."
  value = {
    admin         = aws_secretsmanager_secret.provisioning["signoz-admin"].arn
    slack_webhook = aws_secretsmanager_secret.provisioning["signoz-slack-webhook"].arn
  }
}
