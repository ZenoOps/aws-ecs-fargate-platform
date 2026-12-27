output "alarm_names" {
  description = "Every CloudWatch alarm this module creates."
  value = sort(concat(
    [for alarm in aws_cloudwatch_metric_alarm.tasks_missing : alarm.alarm_name],
    [for alarm in aws_cloudwatch_metric_alarm.scaled : alarm.alarm_name],
    [for alarm in aws_cloudwatch_metric_alarm.rds : alarm.alarm_name],
    [for alarm in aws_cloudwatch_metric_alarm.signoz_status : alarm.alarm_name],
    [
      aws_cloudwatch_metric_alarm.backend_no_healthy_targets.alarm_name,
      aws_cloudwatch_metric_alarm.frontend_no_healthy_targets.alarm_name,
      aws_cloudwatch_metric_alarm.target_5xx_rate.alarm_name,
      aws_cloudwatch_metric_alarm.alb_5xx.alarm_name,
      aws_cloudwatch_metric_alarm.valkey_memory.alarm_name,
      aws_cloudwatch_metric_alarm.worker_backlog.alarm_name,
      aws_cloudwatch_metric_alarm.documents_5xx.alarm_name,
      aws_cloudwatch_metric_alarm.signoz_unhealthy.alarm_name,
      aws_cloudwatch_metric_alarm.log_delivery.alarm_name,
      aws_cloudwatch_metric_alarm.signoz_disk.alarm_name,
      aws_cloudwatch_metric_alarm.certificate_expiry.alarm_name,
    ]
  ))
}

output "notification_targets" {
  description = "Distinct alarm and OK actions across all alarms (topic plus the SigNoz EC2 actions)."
  value = distinct(flatten(concat(
    [for alarm in aws_cloudwatch_metric_alarm.tasks_missing : concat(tolist(alarm.alarm_actions), tolist(alarm.ok_actions))],
    [for alarm in aws_cloudwatch_metric_alarm.rds : concat(tolist(alarm.alarm_actions), tolist(alarm.ok_actions))],
    [for alarm in aws_cloudwatch_metric_alarm.signoz_status : concat(tolist(alarm.alarm_actions), tolist(alarm.ok_actions))],
    [tolist(aws_cloudwatch_metric_alarm.certificate_expiry.alarm_actions)],
  )))
}

output "signoz_recovery_actions" {
  value = { for key, alarm in aws_cloudwatch_metric_alarm.signoz_status : key => tolist(alarm.alarm_actions) }
}

output "rds_event_categories" {
  value = aws_db_event_subscription.rds.event_categories
}

output "log_filter_groups" {
  value = sort([for filter in aws_cloudwatch_log_metric_filter.log_delivery_errors : filter.log_group_name])
}

output "dashboard_name" {
  value = aws_cloudwatch_dashboard.resources.dashboard_name
}
