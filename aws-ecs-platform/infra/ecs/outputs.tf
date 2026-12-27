output "cluster_arn" {
  value = aws_ecs_cluster.main.arn
}

output "operations_topic_arn" {
  value = aws_sns_topic.operations.arn
}

output "services" {
  value = aws_ecs_service.workloads
}

output "container_images" {
  description = "Every container image in the task-definition templates, per family."
  value = merge(
    { for name in keys(local.workloads) : name => concat([local.service_containers[name].image], [for router in local.log_routers[name] : router.image]) },
    { for name, task in local.one_off_tasks : name => [var.template_image_uris[task.image]] },
  )
}

output "task_definitions" {
  value = {
    for name, definition in aws_ecs_task_definition.service : name => definition.arn
  }
}

output "one_off_tasks" {
  value = {
    for name, definition in aws_ecs_task_definition.one_off : name => definition.arn
  }
}

output "scaling_targets" {
  value = aws_appautoscaling_target.service
}

output "utilization_policy_count" {
  value = length(aws_appautoscaling_policy.utilization)
}

output "cpu_burst_services" {
  value = sort(keys(aws_appautoscaling_policy.cpu_burst))
}

output "reserved_setting_names" {
  description = "Setting names the stack provides itself; application_secret_keys must not repeat them."
  value       = local.reserved_names
}

output "log_routing" {
  description = "Per service: the main container's log driver and whether its log router is essential."
  value = {
    for name, container in local.service_containers : name => {
      driver           = container.logConfiguration.logDriver
      router_essential = local.log_routers[name][0].essential
    }
  }
}

output "cluster_name" {
  value = aws_ecs_cluster.main.name
}

output "log_group_names" {
  description = "Workload key => log group holding that service's log-router and Service Connect logs."
  value       = { for name in keys(local.workloads) : name => aws_cloudwatch_log_group.service[name].name }
}
