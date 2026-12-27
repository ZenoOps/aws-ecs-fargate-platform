locals {
  cache_hostname = "cache.${aws_service_discovery_private_dns_namespace.services.name}"
  common_environment = {
    AWS_DEFAULT_REGION        = var.aws_region
    AWS_REGION                = var.aws_region
    VITE_USE_SERVER_LIFESPAN  = "false"
    VITE_DEV_MODE             = "false"
    LITESTAR_APP              = "app.asgi:create_app"
    LITESTAR_KEEPALIVE        = "125"
    OTEL_EXPORTER_INSECURE    = "true"
    DEPLOYMENT_ENVIRONMENT    = var.environment
    PLATFORM_STACK            = local.name
    PLATFORM_METRIC_NAMESPACE = "Platform/App"
    PLATFORM_CACHE_HOST       = local.cache_hostname
  }

  application_secrets = concat(
    [for key in sort(tolist(var.application_secret_keys)) : {
      name      = key
      valueFrom = "${var.runtime_secrets["application"].arn}:${key}::"
    }],
    [for key, arn in var.additional_application_secret_arns : {
      name      = key
      valueFrom = arn
    }]
  )

  reserved_names = toset(concat(
    keys(local.common_environment), keys(var.additional_application_secret_arns),
    ["OTEL_SERVICE_NAME", "LITESTAR_WEB_CONCURRENCY", "PLATFORM_WORKER_PROCESSES", "NUM_WORKERS", "DATABASE_URL", "REDIS_URL", "REDIS_PASSWORD", "LITELLM_MASTER_KEY",
      "PLATFORM_SERVICE", "STORE_MODEL_IN_DB", "VALKEY_MAXMEMORY_MB", "extra_params",
    "RDS_HOST", "RDS_ADMIN_SECRET", "BACKEND_DB_SECRET", "LITELLM_DB_SECRET", "CACHE_SECRET"]
  ))
  port_mappings = {
    backend = [{
      name          = "backend"
      containerPort = 8000
      protocol      = "tcp"
      appProtocol   = "http"
    }]
    worker = []
    litellm = [{
      name          = "litellm"
      containerPort = 4000
      protocol      = "tcp"
      appProtocol   = "http"
    }]
    collabora = [{
      name          = "collabora"
      containerPort = 9980
      protocol      = "tcp"
      appProtocol   = "http"
    }]
    valkey = [{
      name          = "valkey"
      containerPort = 6379
      protocol      = "tcp"
    }]
    frontend = [{
      name          = "frontend"
      containerPort = 4173
      protocol      = "tcp"
      appProtocol   = "http"
    }]
  }
  health_commands = {
    backend   = ["CMD", "python", "/opt/platform/launcher.py", "health", "backend"]
    worker    = ["CMD", "python", "/opt/platform/launcher.py", "health", "worker"]
    litellm   = ["CMD", "python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:4000/health/liveliness', timeout=8)"]
    collabora = ["CMD", "/usr/bin/coolwsd", "--probe", "--use-env-vars"]
    valkey    = ["CMD-SHELL", "REDISCLI_AUTH=\"$REDIS_PASSWORD\" valkey-cli --no-auth-warning ping | grep -q PONG"]
    frontend  = ["CMD-SHELL", "wget -q -O /dev/null http://127.0.0.1:4173/login"]
  }
  workload_commands = {
    backend   = ["python", "/opt/platform/launcher.py", "backend"]
    worker    = ["python", "/opt/platform/launcher.py", "worker"]
    litellm   = ["--config=/app/config.yaml", "--port=4000"]
    collabora = null
    valkey    = null
    frontend  = null
  }
  workload_secrets = {
    backend = concat(local.application_secrets, [
      {
        name      = "DATABASE_URL"
        valueFrom = "${var.runtime_secrets["backend-database"].arn}:database_url::"
      },
      {
        name      = "REDIS_URL"
        valueFrom = "${var.runtime_secrets["valkey"].arn}:url::"
      },
      {
        name      = "LITELLM_MASTER_KEY"
        valueFrom = "${var.runtime_secrets["litellm-database"].arn}:master_key::"
      }
    ])
    worker = concat(local.application_secrets, [
      {
        name      = "DATABASE_URL"
        valueFrom = "${var.runtime_secrets["backend-database"].arn}:database_url::"
      },
      {
        name      = "REDIS_URL"
        valueFrom = "${var.runtime_secrets["valkey"].arn}:url::"
      },
      {
        name      = "LITELLM_MASTER_KEY"
        valueFrom = "${var.runtime_secrets["litellm-database"].arn}:master_key::"
      }
    ])
    litellm = concat(local.application_secrets, [
      {
        name      = "DATABASE_URL"
        valueFrom = "${var.runtime_secrets["litellm-database"].arn}:database_url::"
      },
      {
        name      = "LITELLM_MASTER_KEY"
        valueFrom = "${var.runtime_secrets["litellm-database"].arn}:master_key::"
      }
    ])
    collabora = []
    valkey = [{
      name      = "REDIS_PASSWORD"
      valueFrom = "${var.runtime_secrets["valkey"].arn}:password::"
    }]
    frontend = [{
      name      = "PUBLIC_API_URL"
      valueFrom = "${var.runtime_secrets["application"].arn}:PUBLIC_API_URL::"
    }]
  }
}
