locals {
  service_containers = {
    for service in keys(local.workloads) : service => merge({
      name           = service
      image          = var.template_image_uris[service == "worker" ? "backend" : service]
      essential      = true
      stopTimeout    = 120
      portMappings   = [for mapping in local.port_mappings[service] : merge(mapping, { hostPort = mapping.containerPort })]
      systemControls = []
      volumesFrom    = []
      mountPoints = service == "valkey" ? [{
        sourceVolume  = "cache-data"
        containerPath = "/data"
        readOnly      = false
      }] : []
      environment = [for name, value in merge(local.common_environment, {
        PLATFORM_SERVICE    = service
        STORE_MODEL_IN_DB   = "True"
        VALKEY_MAXMEMORY_MB = tostring(var.valkey_maxmemory_mb)
        extra_params        = "--o:ssl.enable=false --o:ssl.termination=true"
        }, contains(["backend", "worker", "litellm"], service) ? { OTEL_SERVICE_NAME = "${local.name}-${service}" } : {},
        service == "backend" ? { LITESTAR_WEB_CONCURRENCY = tostring(max(1, floor(local.workloads[service].cpu / 1024))) } : {},
        service == "worker" ? { PLATFORM_WORKER_PROCESSES = tostring(max(1, floor(local.workloads[service].cpu / 1024))) } : {},
        service == "litellm" ? { NUM_WORKERS = tostring(max(1, floor(local.workloads[service].cpu / 1024))) } : {}) : {
        name  = name
        value = value
      }]
      secrets = local.workload_secrets[service]
      healthCheck = {
        command     = local.health_commands[service]
        interval    = 30
        timeout     = 10
        retries     = 5
        startPeriod = 300
      }
      logConfiguration = {
        logDriver = "awsfirelens"
        options = {
          Name                      = "opentelemetry"
          Host                      = var.signoz_private_ip
          Port                      = "4318"
          logs_body_key             = "log"
          logs_body_key_attributes  = "true"
          retry_limit               = "3"
          "log-driver-buffer-limit" = "4096"
        }
      }
      dependsOn = [{
        containerName = "log_router"
        condition     = "START"
      }]
      },
      local.workload_commands[service] == null ? {} : {
        command = local.workload_commands[service]
      },
      service == "litellm" ? {
        entryPoint = ["litellm"]
      } : {}
    )
  }

  log_routers = {
    for service in keys(local.workloads) : service => [{
      name              = "log_router"
      image             = var.template_image_uris["fluentbit"]
      essential         = service != "valkey"
      memoryReservation = 128
      user              = "0"
      portMappings      = []
      mountPoints       = []
      systemControls    = []
      volumesFrom       = []
      environment = [{
        name  = "DEPLOYMENT_ENVIRONMENT"
        value = var.environment
      }]
      firelensConfiguration = {
        type = "fluentbit"
        options = {
          "enable-ecs-log-metadata" = "true"
          "config-file-type"        = "file"
          "config-file-value"       = "/fluent-bit/custom/environment.conf"
        }
      }
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.service[service].name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "log-router"
          "mode"                  = "non-blocking"
          "max-buffer-size"       = "10m"
        }
      }
    }]
  }
}
