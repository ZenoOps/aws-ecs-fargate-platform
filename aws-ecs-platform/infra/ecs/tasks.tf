resource "aws_ecs_task_definition" "service" {
  for_each                 = local.workloads
  family                   = "${local.name}-${each.key}"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = each.value.cpu
  memory                   = each.value.memory
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task[each.key].arn
  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }
  dynamic "volume" {
    for_each = each.key == "valkey" ? [1] : []
    content {
      name = "cache-data"
      efs_volume_configuration {
        file_system_id     = aws_efs_file_system.valkey.id
        transit_encryption = "ENABLED"
        authorization_config {
          access_point_id = aws_efs_access_point.valkey.id
          iam             = "ENABLED"
        }
      }
    }
  }
  container_definitions = jsonencode(concat(
    [local.service_containers[each.key]],
    local.log_routers[each.key]
  ))
}

locals {
  one_off_tasks = {
    bootstrap = {
      image   = "backend"
      role    = "bootstrap"
      command = ["python", "/opt/platform/bootstrap_database.py"]
    }
    migrator = {
      image   = "backend"
      role    = "migrator"
      command = ["litestar", "database", "upgrade", "--no-prompt"]
    }
    litellm-migrator = {
      image   = "litellm"
      role    = "litellm"
      command = ["/opt/platform/litellm_migrate.py"]
    }
    smoke = {
      image   = "backend"
      role    = "migrator"
      command = ["python", "/opt/platform/launcher.py", "smoke"]
    }
  }
}

resource "aws_ecs_task_definition" "one_off" {
  for_each                 = local.one_off_tasks
  family                   = "${local.name}-${each.key}"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 2048
  memory                   = 4096
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task[each.value.role].arn
  container_definitions = jsonencode([{
    name           = each.key
    image          = var.template_image_uris[each.value.image]
    essential      = true
    command        = each.value.command
    stopTimeout    = 120
    portMappings   = []
    mountPoints    = []
    systemControls = []
    volumesFrom    = []
    entryPoint     = each.value.image == "litellm" ? ["python"] : ["tini", "--"]
    environment = [for name, value in merge(local.common_environment, {
      RDS_HOST          = var.rds_address
      RDS_ADMIN_SECRET  = var.rds_admin_secret_arn
      BACKEND_DB_SECRET = var.runtime_secrets["backend-database"].arn
      LITELLM_DB_SECRET = var.runtime_secrets["litellm-database"].arn
      CACHE_SECRET      = var.runtime_secrets["valkey"].arn
      }, each.key == "bootstrap" ? {} : { OTEL_SERVICE_NAME = "${local.name}-${each.key}" }) : {
      name  = name
      value = value
    }]
    secrets = each.key == "bootstrap" ? [] : (each.value.image == "litellm" ? local.workload_secrets.litellm : local.workload_secrets.backend)
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.service[each.key == "smoke" ? "migrator" : each.key].name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = each.key
      }
    }
  }])
}
