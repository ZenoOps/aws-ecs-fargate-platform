resource "aws_secretsmanager_secret" "runtime" {
  for_each                = toset(["backend-database", "litellm-database", "valkey", "application"])
  name                    = "${var.name}/${each.key}"
  recovery_window_in_days = 7
}
