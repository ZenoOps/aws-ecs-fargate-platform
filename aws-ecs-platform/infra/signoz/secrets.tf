resource "aws_secretsmanager_secret" "provisioning" {
  for_each = {
    signoz-admin         = "SigNoz admin login, written by scripts/provision_signoz.py."
    signoz-slack-webhook = "Slack incoming-webhook URL for SigNoz alerts, written by an operator."
  }
  name                    = "${var.name}/${each.key}"
  description             = each.value
  recovery_window_in_days = 7
}
