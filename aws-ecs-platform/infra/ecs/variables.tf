variable "additional_application_secret_arns" {
  type = map(string)
}

variable "alert_email" {
  type = string
}

variable "application_secret_keys" {
  type = set(string)
}

variable "application_subnet_ids" {
  type = map(string)
}

variable "aws_region" {
  type = string
}

variable "cpu_targets" {
  description = "Target-tracking CPU (%) per scalable service."
  type        = map(number)
}

variable "documents_bucket" {
  type = object({
    id                          = string
    arn                         = string
    bucket_regional_domain_name = string
  })
}

variable "efs_security_group_id" {
  type = string
}

variable "environment" {
  type = string
}

variable "template_image_uris" {
  description = "Placeholder image per ECR repository for the task-definition templates; releases replace them with digests."
  type        = map(string)
  validation {
    condition     = toset(keys(var.template_image_uris)) == toset(["backend", "litellm", "collabora", "valkey", "fluentbit", "frontend"])
    error_message = "Bootstrap must provide all six ECR repositories: backend, litellm, collabora, valkey, fluentbit, frontend."
  }
}

variable "memory_target" {
  type = number
}

variable "name" {
  type = string
}

variable "rds_address" {
  type = string
}

variable "rds_admin_secret_arn" {
  type = string
}

variable "runtime_secrets" {
  type = map(object({
    arn = string
  }))
}

variable "signoz_private_ip" {
  type = string
}

variable "backend_blue_target_group_arn" {
  type = string
}

variable "backend_green_target_group_arn" {
  type = string
}

variable "backend_production_listener_rule_arn" {
  type = string
}

variable "frontend_blue_target_group_arn" {
  type = string
}

variable "frontend_green_target_group_arn" {
  type = string
}

variable "frontend_production_listener_rule_arn" {
  type = string
}

variable "blue_green_bake_time_minutes" {
  type = number
}

variable "valkey_maxmemory_mb" {
  type = number
}

variable "vpc_id" {
  type = string
}

variable "workload_security_group_ids" {
  type = map(string)
}

variable "workload_sizing" {
  type = map(object({
    cpu     = number
    memory  = number
    minimum = number
    maximum = number
  }))
}
