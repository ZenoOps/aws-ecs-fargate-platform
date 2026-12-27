locals {
  utilization_policies = merge(
    {
      for service in keys(local.scalable) : "${service}-cpu" => {
        service = service
        metric  = "ECSServiceAverageCPUUtilization"
        target  = var.cpu_targets[service]
      }
    },
    {
      for service in keys(local.scalable) : "${service}-memory" => {
        service = service
        metric  = "ECSServiceAverageMemoryUtilization"
        target  = var.memory_target
      }
    }
  )

  cpu_burst_services = toset([for service in ["backend", "worker", "litellm"] : service if contains(keys(local.scalable), service)])
  cpu_burst = {
    threshold = 85
    percent   = 50
    cooldown  = 120
  }
}

resource "aws_appautoscaling_target" "service" {
  for_each           = local.scalable
  service_namespace  = "ecs"
  scalable_dimension = "ecs:service:DesiredCount"
  resource_id        = "service/${aws_ecs_cluster.main.name}/${aws_ecs_service.workloads[each.key].name}"
  min_capacity       = 0
  max_capacity       = each.value.maximum
  suspended_state {
    dynamic_scaling_in_suspended  = true
    dynamic_scaling_out_suspended = true
    scheduled_scaling_suspended   = true
  }
  lifecycle {
    ignore_changes = [suspended_state, min_capacity]
  }
}

resource "aws_appautoscaling_policy" "utilization" {
  for_each           = local.utilization_policies
  name               = "${local.name}-${each.key}"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = "ecs"
  scalable_dimension = "ecs:service:DesiredCount"
  resource_id        = aws_appautoscaling_target.service[each.value.service].resource_id
  target_tracking_scaling_policy_configuration {
    target_value       = each.value.target
    scale_out_cooldown = 60
    scale_in_cooldown  = 600
    predefined_metric_specification {
      predefined_metric_type = each.value.metric
    }
  }
}

resource "aws_appautoscaling_policy" "cpu_burst" {
  for_each           = local.cpu_burst_services
  name               = "${local.name}-${each.key}-cpu-burst"
  policy_type        = "StepScaling"
  service_namespace  = "ecs"
  scalable_dimension = "ecs:service:DesiredCount"
  resource_id        = aws_appautoscaling_target.service[each.key].resource_id
  step_scaling_policy_configuration {
    adjustment_type          = "PercentChangeInCapacity"
    min_adjustment_magnitude = 1
    cooldown                 = local.cpu_burst.cooldown
    metric_aggregation_type  = "Average"
    step_adjustment {
      metric_interval_lower_bound = 0
      scaling_adjustment          = local.cpu_burst.percent
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "cpu_burst" {
  for_each            = local.cpu_burst_services
  alarm_name          = "${local.name}-${each.key}-cpu-burst"
  alarm_description   = "Scaling trigger, no action needed: ${each.key} average CPU reached ${local.cpu_burst.threshold}% for one minute, so ${local.cpu_burst.percent}% more tasks are added (at least one)."
  namespace           = "AWS/ECS"
  metric_name         = "CPUUtilization"
  dimensions          = { ClusterName = aws_ecs_cluster.main.name, ServiceName = aws_ecs_service.workloads[each.key].name }
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 1
  threshold           = local.cpu_burst.threshold
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_appautoscaling_policy.cpu_burst[each.key].arn]
}

resource "aws_cloudwatch_metric_alarm" "worker_unavailable" {
  alarm_name  = "${local.name}-workers-unavailable"
  namespace   = "AWS/ECS"
  metric_name = "CPUUtilization"
  dimensions = {
    ClusterName = aws_ecs_cluster.main.name
    ServiceName = aws_ecs_service.workloads["worker"].name
  }
  comparison_operator = "LessThanThreshold"
  threshold           = -1
  evaluation_periods  = 5
  period              = 60
  statistic           = "Average"
  treat_missing_data  = "breaching"
  alarm_actions       = [aws_sns_topic.operations.arn]
}
