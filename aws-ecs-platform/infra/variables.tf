variable "aws_region" {
  type    = string
  default = "eu-west-1"
  validation {
    condition     = var.aws_region == "eu-west-1"
    error_message = "This stack is designed for eu-west-1; every resource, including the ALB certificate, is created there."
  }
}

variable "project" {
  type = string
}

variable "environment" {
  type = string
}

variable "workload_sizing" {
  type = map(object({
    cpu     = number
    memory  = number
    minimum = number
    maximum = number
  }))
  default = {
    backend = {
      cpu     = 4096
      memory  = 8192
      minimum = 2
      maximum = 6
    }
    worker = {
      cpu     = 4096
      memory  = 16384
      minimum = 3
      maximum = 9
    }
    litellm = {
      cpu     = 2048
      memory  = 4096
      minimum = 2
      maximum = 4
    }
    collabora = {
      cpu     = 2048
      memory  = 4096
      minimum = 2
      maximum = 4
    }
    valkey = {
      cpu     = 4096
      memory  = 30720
      minimum = 1
      maximum = 1
    }
    frontend = {
      cpu     = 1024
      memory  = 2048
      minimum = 2
      maximum = 4
    }
  }
  validation {
    condition = toset(keys(var.workload_sizing)) == toset([
      "backend", "worker", "litellm", "collabora", "valkey", "frontend"
    ])
    error_message = "Provide sizing for backend, worker, LiteLLM, Collabora, Valkey and the frontend."
  }

  validation {
    condition = alltrue([
      for size in values(var.workload_sizing) :
      size.minimum >= 1 && floor(size.minimum) == size.minimum &&
      size.maximum >= size.minimum && floor(size.maximum) == size.maximum
    ])
    error_message = "Task counts must be whole numbers, with maximum >= minimum >= 1."
  }

  validation {
    condition = alltrue([
      for size in values(var.workload_sizing) :
      contains(lookup(local.fargate_memory_mib, tostring(size.cpu), []), size.memory)
    ])
    error_message = "Choose a supported Linux Fargate CPU/memory pair from fargate_memory_mib."
  }

  validation {
    condition = alltrue([
      for name, size in var.workload_sizing :
      name == "valkey" || size.minimum >= 2
    ])
    error_message = "Every replicated service needs minimum >= 2 so one task or zone can fail without an outage."
  }

  validation {
    condition = try(
      var.workload_sizing.valkey.minimum == 1 && var.workload_sizing.valkey.maximum == 1,
      false
    )
    error_message = "Valkey must remain a single writer: minimum = maximum = 1."
  }
}

variable "cpu_targets" {
  type = map(number)
  default = {
    backend   = 60
    worker    = 60
    litellm   = 60
    collabora = 70
    frontend  = 70
  }
  validation {
    condition     = toset(keys(var.cpu_targets)) == toset(["backend", "worker", "litellm", "collabora", "frontend"])
    error_message = "Give a CPU target for backend, worker, LiteLLM, Collabora and the frontend (Valkey does not scale)."
  }
  validation {
    condition     = alltrue([for target in values(var.cpu_targets) : target >= 20 && target <= 80])
    error_message = "Choose CPU targets between 20 and 80 percent; the burst scale-out starts at 85%."
  }
}

variable "memory_target" {
  type    = number
  default = 80
  validation {
    condition     = var.memory_target >= 20 && var.memory_target <= 85
    error_message = "Choose a memory utilization target between 20 and 85 percent."
  }
}

variable "worker_backlog_alarm_threshold" {
  description = "Pending jobs per ready worker task that raise the worker-backlog alarm. It does not scale the workers."
  type        = number
  default     = 10
  validation {
    condition     = var.worker_backlog_alarm_threshold > 0
    error_message = "Choose a positive number of pending jobs per worker."
  }
}

variable "alert_email" {
  description = "Optional SNS email subscription; confirm the AWS subscription email after apply."
  type        = string
  default     = null
}

variable "application_secret_keys" {
  type    = set(string)
  default = ["SECRET_KEY", "EXAMPLE_API_KEY"]
}

variable "additional_application_secret_arns" {
  description = "Optional ECS secret selectors keyed by environment name, for example other model-provider or integration credentials."
  type        = map(string)
  default     = {}
  validation {
    condition = length(setintersection(toset(keys(var.additional_application_secret_arns)), toset([
      "OIDC_CLIENT_ID", "OIDC_CLIENT_SECRET", "OIDC_ISSUER_URL"
    ]))) == 0
    error_message = "Cognito OIDC settings are managed by the cognito module; remove their manual secret selectors."
  }
}

variable "valkey_maxmemory_mb" {
  description = "Dataset memory ceiling, leaving task RAM for AOF rewriting and buffers. noeviction preserves queue/state keys."
  type        = number
  default     = 15360
  validation {
    condition     = var.valkey_maxmemory_mb > 0 && var.valkey_maxmemory_mb <= var.workload_sizing.valkey.memory / 2
    error_message = "Reserve at least half of the Valkey task RAM for buffers and AOF rewrite overhead."
  }
}

locals {
  fargate_memory_mib = {
    "256"  = [512, 1024, 2048]
    "512"  = [1024, 2048, 3072, 4096]
    "1024" = range(2048, 8193, 1024)
    "2048" = range(4096, 16385, 1024)
    "4096" = range(8192, 30721, 1024)
  }
}

variable "bootstrap_state_bucket" {
  description = "Existing S3 bucket containing this environment's bootstrap.tfstate."
  type        = string
}

variable "blue_green_bake_time_minutes" {
  description = "Blue-green bake time for the backend and the frontend: how long the previous release keeps running after traffic switches, for instant rollback."
  type        = number
  default     = 15
  validation {
    condition     = var.blue_green_bake_time_minutes >= 0 && var.blue_green_bake_time_minutes <= 1440 && floor(var.blue_green_bake_time_minutes) == var.blue_green_bake_time_minutes
    error_message = "Use whole minutes from 0 to 1440."
  }
}
