locals {
  notify = [var.topic_arn]
}

resource "aws_cloudwatch_metric_alarm" "tasks_missing" {
  for_each            = var.services
  alarm_name          = "${var.name}-${each.key}-tasks-missing"
  alarm_description   = "${each.key}: fewer tasks running than desired for 10 minutes."
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  evaluation_periods  = 10
  datapoints_to_alarm = 10
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.notify
  ok_actions          = local.notify
  metric_query {
    id          = "missing"
    expression  = "desired - running"
    label       = "Desired minus running tasks"
    return_data = true
  }
  metric_query {
    id = "desired"
    metric {
      namespace   = "ECS/ContainerInsights"
      metric_name = "DesiredTaskCount"
      period      = 60
      stat        = "Maximum"
      dimensions  = { ClusterName = var.cluster_name, ServiceName = each.value }
    }
  }
  metric_query {
    id = "running"
    metric {
      namespace   = "ECS/ContainerInsights"
      metric_name = "RunningTaskCount"
      period      = 60
      stat        = "Minimum"
      dimensions  = { ClusterName = var.cluster_name, ServiceName = each.value }
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "scaled" {
  for_each = merge([
    for key, service in var.services : {
      "${key}-scaled-out" = { key = key, service = service, operator = "GreaterThanThreshold", change = "added" }
      "${key}-scaled-in"  = { key = key, service = service, operator = "LessThanThreshold", change = "removed" }
    } if key != "valkey"
  ]...)
  alarm_name          = "${var.name}-${each.key}"
  alarm_description   = "${each.value.key}: tasks were ${each.value.change}. The datapoint that is not 0 is how many. For information; no action needed."
  comparison_operator = each.value.operator
  threshold           = 0
  evaluation_periods  = 3
  datapoints_to_alarm = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.notify
  metric_query {
    id          = "change"
    expression  = "DIFF(desired)"
    label       = "Tasks added (negative: removed)"
    return_data = true
  }
  metric_query {
    id = "desired"
    metric {
      namespace   = "ECS/ContainerInsights"
      metric_name = "DesiredTaskCount"
      period      = 60
      stat        = "Maximum"
      dimensions  = { ClusterName = var.cluster_name, ServiceName = each.value.service }
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "backend_no_healthy_targets" {
  alarm_name          = "${var.name}-backend-no-healthy-targets"
  alarm_description   = "No healthy backend target in either blue-green target group: the API is down."
  comparison_operator = "LessThanThreshold"
  threshold           = 1
  evaluation_periods  = 3
  datapoints_to_alarm = 3
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.notify
  ok_actions          = local.notify
  metric_query {
    id          = "healthy"
    expression  = "SUM(METRICS())"
    label       = "Healthy backend targets"
    return_data = true
  }
  dynamic "metric_query" {
    for_each = { for index, suffix in var.backend_target_group_arn_suffixes : "tg${index}" => suffix }
    content {
      id = metric_query.key
      metric {
        namespace   = "AWS/ApplicationELB"
        metric_name = "HealthyHostCount"
        period      = 60
        stat        = "Minimum"
        dimensions  = { LoadBalancer = var.alb_arn_suffix, TargetGroup = metric_query.value }
      }
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "frontend_no_healthy_targets" {
  alarm_name          = "${var.name}-frontend-no-healthy-targets"
  alarm_description   = "No healthy frontend target in either blue-green target group: the web app is down."
  comparison_operator = "LessThanThreshold"
  threshold           = 1
  evaluation_periods  = 3
  datapoints_to_alarm = 3
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.notify
  ok_actions          = local.notify
  metric_query {
    id          = "healthy"
    expression  = "SUM(METRICS())"
    label       = "Healthy frontend targets"
    return_data = true
  }
  dynamic "metric_query" {
    for_each = { for index, suffix in var.frontend_target_group_arn_suffixes : "tg${index}" => suffix }
    content {
      id = metric_query.key
      metric {
        namespace   = "AWS/ApplicationELB"
        metric_name = "HealthyHostCount"
        period      = 60
        stat        = "Minimum"
        dimensions  = { LoadBalancer = var.alb_arn_suffix, TargetGroup = metric_query.value }
      }
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "target_5xx_rate" {
  alarm_name          = "${var.name}-target-5xx-rate"
  alarm_description   = "More than 5% of requests answered with 5xx by the backend or frontend over 5 minutes (ignored below 20 requests)."
  comparison_operator = "GreaterThanThreshold"
  threshold           = 5
  evaluation_periods  = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.notify
  ok_actions          = local.notify
  metric_query {
    id          = "rate"
    expression  = "IF(requests >= 20, 100 * errors / requests, 0)"
    label       = "Target 5xx (%)"
    return_data = true
  }
  metric_query {
    id = "errors"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "HTTPCode_Target_5XX_Count"
      period      = 300
      stat        = "Sum"
      dimensions  = { LoadBalancer = var.alb_arn_suffix }
    }
  }
  metric_query {
    id = "requests"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "RequestCount"
      period      = 300
      stat        = "Sum"
      dimensions  = { LoadBalancer = var.alb_arn_suffix }
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "alb_5xx" {
  alarm_name          = "${var.name}-alb-generated-5xx"
  alarm_description   = "The ALB itself returned 10 or more 5xx responses in 5 minutes: users are seeing raw error pages."
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HTTPCode_ELB_5XX_Count"
  dimensions          = { LoadBalancer = var.alb_arn_suffix }
  statistic           = "Sum"
  period              = 300
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = 10
  evaluation_periods  = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.notify
  ok_actions          = local.notify
}

resource "aws_cloudwatch_metric_alarm" "rds" {
  for_each = {
    free-storage = { metric = "FreeStorageSpace", stat = "Minimum", operator = "LessThanThreshold", threshold = 10 * 1024 * 1024 * 1024, periods = 1, description = "Less than 10 GiB of database storage free." }
    cpu          = { metric = "CPUUtilization", stat = "Average", operator = "GreaterThanThreshold", threshold = 80, periods = 3, description = "Database CPU above 80% for 15 minutes." }
    connections  = { metric = "DatabaseConnections", stat = "Maximum", operator = "GreaterThanThreshold", threshold = var.rds_connections_threshold, periods = 2, description = "Database connections near the instance limit for 10 minutes." }
  }
  alarm_name          = "${var.name}-rds-${each.key}"
  alarm_description   = each.value.description
  namespace           = "AWS/RDS"
  metric_name         = each.value.metric
  dimensions          = { DBInstanceIdentifier = var.rds_identifier }
  statistic           = each.value.stat
  period              = 300
  comparison_operator = each.value.operator
  threshold           = each.value.threshold
  evaluation_periods  = each.value.periods
  datapoints_to_alarm = each.value.periods
  treat_missing_data  = "breaching"
  alarm_actions       = local.notify
  ok_actions          = local.notify
}

resource "aws_db_event_subscription" "rds" {
  name             = "${var.name}-rds"
  sns_topic        = var.topic_arn
  source_type      = "db-instance"
  source_ids       = [var.rds_identifier]
  event_categories = ["availability", "failover", "failure", "low storage"]
}

resource "aws_cloudwatch_metric_alarm" "valkey_memory" {
  alarm_name          = "${var.name}-valkey-memory"
  alarm_description   = "Valkey memory is near its dataset ceiling; with noeviction, writes fail at the ceiling."
  namespace           = "AWS/ECS"
  metric_name         = "MemoryUtilization"
  dimensions          = { ClusterName = var.cluster_name, ServiceName = var.services["valkey"] }
  statistic           = "Maximum"
  period              = 300
  comparison_operator = "GreaterThanThreshold"
  threshold           = var.valkey_memory_percent_threshold
  evaluation_periods  = 2
  datapoints_to_alarm = 2
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.notify
  ok_actions          = local.notify
}

resource "aws_cloudwatch_metric_alarm" "worker_backlog" {
  alarm_name          = "${var.name}-worker-backlog"
  alarm_description   = "Pending jobs per ready worker stayed above the alarm level for 15 minutes."
  namespace           = "Platform/App"
  metric_name         = "BacklogPerReadyWorker"
  dimensions          = { Stack = var.name }
  statistic           = "Maximum"
  period              = 300
  comparison_operator = "GreaterThanThreshold"
  threshold           = var.worker_backlog_threshold
  evaluation_periods  = 3
  datapoints_to_alarm = 3
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.notify
  ok_actions          = local.notify
}

resource "aws_cloudwatch_metric_alarm" "documents_5xx" {
  alarm_name          = "${var.name}-documents-s3-5xx"
  alarm_description   = "The documents bucket returned 5 or more server errors in 5 minutes."
  namespace           = "AWS/S3"
  metric_name         = "5xxErrors"
  dimensions          = { BucketName = var.documents_bucket, FilterId = "EntireBucket" }
  statistic           = "Sum"
  period              = 300
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = 5
  evaluation_periods  = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.notify
  ok_actions          = local.notify
}

resource "aws_cloudwatch_metric_alarm" "signoz_unhealthy" {
  alarm_name          = "${var.name}-signoz-unhealthy"
  alarm_description   = "The SigNoz ALB has no healthy target: SigNoz UI/API is down, so its own alerts cannot fire."
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HealthyHostCount"
  dimensions          = { LoadBalancer = var.signoz_alb_arn_suffix, TargetGroup = var.signoz_target_group_arn_suffix }
  statistic           = "Minimum"
  period              = 60
  comparison_operator = "LessThanThreshold"
  threshold           = 1
  evaluation_periods  = 3
  datapoints_to_alarm = 3
  treat_missing_data  = "breaching"
  alarm_actions       = local.notify
  ok_actions          = local.notify
}

resource "aws_cloudwatch_log_metric_filter" "log_delivery_errors" {
  for_each       = var.log_group_names
  name           = "${var.name}-${each.key}-log-delivery-errors"
  log_group_name = each.value
  pattern        = "?\"failed to flush chunk\" ?\"cannot be retried\""
  metric_transformation {
    namespace     = "Platform/App"
    name          = "LogDeliveryErrors"
    value         = "1"
    default_value = "0"
  }
}

resource "aws_cloudwatch_metric_alarm" "log_delivery" {
  alarm_name          = "${var.name}-logs-not-reaching-signoz"
  alarm_description   = "Log routers failed to deliver logs to SigNoz 10 or more times in 10 minutes."
  namespace           = "Platform/App"
  metric_name         = "LogDeliveryErrors"
  statistic           = "Sum"
  period              = 600
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = 10
  evaluation_periods  = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.notify
  ok_actions          = local.notify
  depends_on          = [aws_cloudwatch_log_metric_filter.log_delivery_errors]
}

resource "aws_cloudwatch_metric_alarm" "signoz_status" {
  for_each = {
    system   = { metric = "StatusCheckFailed_System", action = "recover", periods = 2, description = "SigNoz host hardware/AWS-side check failed: recovering the instance onto healthy hardware." }
    instance = { metric = "StatusCheckFailed_Instance", action = "reboot", periods = 3, description = "SigNoz operating system check failed: rebooting the instance." }
  }
  alarm_name          = "${var.name}-signoz-${each.key}-check"
  alarm_description   = each.value.description
  namespace           = "AWS/EC2"
  metric_name         = each.value.metric
  dimensions          = { InstanceId = var.signoz_instance_id }
  statistic           = "Maximum"
  period              = 60
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = 1
  evaluation_periods  = each.value.periods
  datapoints_to_alarm = each.value.periods
  treat_missing_data  = "missing"
  alarm_actions       = ["arn:aws:automate:${var.aws_region}:ec2:${each.value.action}", var.topic_arn]
  ok_actions          = local.notify
}

resource "aws_cloudwatch_metric_alarm" "signoz_disk" {
  alarm_name          = "${var.name}-signoz-disk"
  alarm_description   = "SigNoz disk above 80% (or the disk metric stopped): logs and traces will stop being stored when it fills."
  namespace           = "CWAgent"
  metric_name         = "disk_used_percent"
  dimensions          = { InstanceId = var.signoz_instance_id, path = "/" }
  statistic           = "Maximum"
  period              = 300
  comparison_operator = "GreaterThanThreshold"
  threshold           = 80
  evaluation_periods  = 3
  datapoints_to_alarm = 3
  treat_missing_data  = "breaching"
  alarm_actions       = local.notify
  ok_actions          = local.notify
}

resource "aws_cloudwatch_metric_alarm" "certificate_expiry" {
  alarm_name          = "${var.name}-certificate-expiry"
  alarm_description   = "The shared ACM certificate expires in less than 14 days: automatic renewal has not completed."
  namespace           = "AWS/CertificateManager"
  metric_name         = "DaysToExpiry"
  dimensions          = { CertificateArn = var.certificate_arn }
  statistic           = "Minimum"
  period              = 86400
  comparison_operator = "LessThanThreshold"
  threshold           = 14
  evaluation_periods  = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.notify
  ok_actions          = local.notify
}
