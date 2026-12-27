resource "aws_ecs_service" "workloads" {
  for_each                           = local.workloads
  name                               = "${local.name}-${each.key}"
  cluster                            = aws_ecs_cluster.main.id
  task_definition                    = aws_ecs_task_definition.service[each.key].arn
  desired_count                      = 0
  launch_type                        = "FARGATE"
  platform_version                   = "1.4.0"
  availability_zone_rebalancing      = each.key == "valkey" ? "DISABLED" : "ENABLED"
  deployment_minimum_healthy_percent = each.key == "valkey" ? 0 : 100
  deployment_maximum_percent         = each.key == "valkey" ? 100 : 200
  health_check_grace_period_seconds  = each.key == "backend" ? 300 : each.key == "frontend" ? 120 : null
  enable_ecs_managed_tags            = true
  propagate_tags                     = "TASK_DEFINITION"
  enable_execute_command             = true
  deployment_circuit_breaker {
    enable   = true
    rollback = each.key != "valkey"
  }
  dynamic "deployment_configuration" {
    for_each = contains(["backend", "frontend"], each.key) ? [1] : []
    content {
      strategy             = "BLUE_GREEN"
      bake_time_in_minutes = tostring(var.blue_green_bake_time_minutes)
      lifecycle_hook {
        hook_target_arn  = aws_lambda_function.blue_green_check.arn
        role_arn         = aws_iam_role.blue_green_hook.arn
        lifecycle_stages = ["POST_SCALE_UP"]
        timeout_configuration {
          action             = "ROLLBACK"
          timeout_in_minutes = 20
        }
      }
    }
  }
  network_configuration {
    subnets          = values(var.application_subnet_ids)
    security_groups  = [var.workload_security_group_ids[each.key]]
    assign_public_ip = false
  }
  dynamic "load_balancer" {
    for_each = each.key == "backend" ? [1] : []
    content {
      target_group_arn = var.backend_blue_target_group_arn
      container_name   = "backend"
      container_port   = 8000
      advanced_configuration {
        alternate_target_group_arn = var.backend_green_target_group_arn
        production_listener_rule   = var.backend_production_listener_rule_arn
        role_arn                   = aws_iam_role.blue_green_load_balancer.arn
      }
    }
  }
  dynamic "load_balancer" {
    for_each = each.key == "frontend" ? [1] : []
    content {
      target_group_arn = var.frontend_blue_target_group_arn
      container_name   = "frontend"
      container_port   = 4173
      advanced_configuration {
        alternate_target_group_arn = var.frontend_green_target_group_arn
        production_listener_rule   = var.frontend_production_listener_rule_arn
        role_arn                   = aws_iam_role.blue_green_load_balancer.arn
      }
    }
  }
  dynamic "service_registries" {
    for_each = each.key == "valkey" ? [1] : []
    content {
      registry_arn = aws_service_discovery_service.valkey.arn
    }
  }
  dynamic "service_connect_configuration" {
    for_each = each.key != "valkey" ? [1] : []
    content {
      enabled   = true
      namespace = aws_service_discovery_private_dns_namespace.services.arn
      dynamic "service" {
        for_each = contains(["backend", "litellm", "collabora"], each.key) ? [each.key] : []
        content {
          port_name      = service.value
          discovery_name = service.value
          client_alias {
            dns_name = service.value
            port     = service.value == "backend" ? 8000 : service.value == "litellm" ? 4000 : 9980
          }
          timeout {
            per_request_timeout_seconds = 300
            idle_timeout_seconds        = 300
          }
        }
      }
      log_configuration {
        log_driver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.service[each.key].name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "service-connect"
        }
      }
    }
  }
  lifecycle {
    ignore_changes = [desired_count, task_definition, deployment_configuration[0].lifecycle_hook]
  }
  depends_on = [
    aws_efs_mount_target.valkey, aws_iam_role_policy.execution_secrets,
    aws_iam_role_policy_attachment.blue_green_load_balancer, aws_iam_role_policy.blue_green_hook,
  ]
}
