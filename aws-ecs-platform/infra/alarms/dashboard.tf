locals {
  dashboard_services = [for key in ["backend", "worker", "litellm", "collabora", "valkey", "frontend"] : key if contains(keys(var.services), key)]
  dashboard_rds_y    = 1 + 6 * length(local.dashboard_services)
  dashboard_signoz_y = local.dashboard_rds_y + 7
  percent_axis       = { left = { min = 0, max = 100, showUnits = false, label = "%" } }
  ecs_percent_axis   = { left = { min = 0, showUnits = false, label = "%" } }

  dashboard_service_widgets = flatten([
    for index, key in local.dashboard_services : [
      for column, widget in [
        {
          title = "${key}: CPU %", axis = local.ecs_percent_axis, metrics = [
            ["AWS/ECS", "CPUUtilization", "ClusterName", var.cluster_name, "ServiceName", var.services[key], { stat = "Average", label = "Average across tasks" }],
            ["AWS/ECS", "CPUUtilization", "ClusterName", var.cluster_name, "ServiceName", var.services[key], { stat = "Maximum", label = "Maximum" }],
          ]
        },
        {
          title = "${key}: memory %", axis = local.ecs_percent_axis, metrics = [
            ["AWS/ECS", "MemoryUtilization", "ClusterName", var.cluster_name, "ServiceName", var.services[key], { stat = "Average", label = "Average across tasks" }],
            ["AWS/ECS", "MemoryUtilization", "ClusterName", var.cluster_name, "ServiceName", var.services[key], { stat = "Maximum", label = "Maximum" }],
          ]
        },
        {
          title = "${key}: tasks", axis = { left = { min = 0, showUnits = false } }, metrics = [
            ["ECS/ContainerInsights", "RunningTaskCount", "ClusterName", var.cluster_name, "ServiceName", var.services[key], { stat = "Maximum", label = "Running" }],
            ["ECS/ContainerInsights", "DesiredTaskCount", "ClusterName", var.cluster_name, "ServiceName", var.services[key], { stat = "Maximum", label = "Desired" }],
          ]
        },
        ] : {
        type   = "metric"
        x      = column * 8
        y      = 1 + index * 6
        width  = 8
        height = 6
        properties = {
          title    = widget.title
          region   = var.aws_region
          view     = "timeSeries"
          stacked  = false
          period   = 60
          liveData = true
          yAxis    = widget.axis
          metrics  = widget.metrics
        }
      }
    ]
  ])

  dashboard_widgets = concat(
    [{ type = "text", x = 0, y = 0, width = 24, height = 1, properties = { markdown = "## ECS services: CPU and memory as % of each task's size; Maximum is the busiest task" } }],
    local.dashboard_service_widgets,
    [
      { type = "text", x = 0, y = local.dashboard_rds_y, width = 24, height = 1, properties = { markdown = "## RDS PostgreSQL (${var.rds_identifier})" } },
      {
        type = "metric", x = 0, y = local.dashboard_rds_y + 1, width = 12, height = 6
        properties = {
          title = "RDS: CPU %", region = var.aws_region, view = "timeSeries", stacked = false, period = 60, liveData = true
          yAxis = local.percent_axis
          metrics = [
            ["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", var.rds_identifier, { stat = "Average", label = "CPU %" }],
          ]
        }
      },
      {
        type = "metric", x = 12, y = local.dashboard_rds_y + 1, width = 12, height = 6
        properties = {
          title = "RDS: free memory (GiB)", region = var.aws_region, view = "timeSeries", stacked = false, period = 60, liveData = true
          yAxis = { left = { min = 0, showUnits = false, label = "GiB" } }
          metrics = [
            [{ expression = "m1 / 1073741824", id = "e1", label = "Free memory (GiB)" }],
            ["AWS/RDS", "FreeableMemory", "DBInstanceIdentifier", var.rds_identifier, { id = "m1", stat = "Minimum", visible = false }],
          ]
        }
      },
      { type = "text", x = 0, y = local.dashboard_signoz_y, width = 24, height = 1, properties = { markdown = "## SigNoz host (${var.signoz_instance_id}), from its CloudWatch agent" } },
      {
        type = "metric", x = 0, y = local.dashboard_signoz_y + 1, width = 12, height = 6
        properties = {
          title = "SigNoz host: CPU %", region = var.aws_region, view = "timeSeries", stacked = false, period = 60, liveData = true
          yAxis = local.percent_axis
          metrics = [
            ["CWAgent", "cpu_usage_active", "InstanceId", var.signoz_instance_id, "cpu", "cpu-total", { stat = "Average", label = "CPU %" }],
          ]
        }
      },
      {
        type = "metric", x = 12, y = local.dashboard_signoz_y + 1, width = 12, height = 6
        properties = {
          title = "SigNoz host: memory %", region = var.aws_region, view = "timeSeries", stacked = false, period = 60, liveData = true
          yAxis = local.percent_axis
          metrics = [
            ["CWAgent", "mem_used_percent", "InstanceId", var.signoz_instance_id, { stat = "Average", label = "Memory %" }],
          ]
        }
      },
    ],
  )
}

resource "aws_cloudwatch_dashboard" "resources" {
  dashboard_name = "${var.name}-resources"
  dashboard_body = jsonencode({
    start          = "-PT3H"
    periodOverride = "inherit"
    widgets        = local.dashboard_widgets
  })
}
