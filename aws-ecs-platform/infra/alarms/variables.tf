variable "name" {
  type = string
}

variable "aws_region" {
  type = string
}

variable "topic_arn" {
  description = "SNS operations topic; alarms and recoveries notify it (alert_email subscribes)."
  type        = string
}

variable "cluster_name" {
  type = string
}

variable "services" {
  description = "Workload key => ECS service name."
  type        = map(string)
}

variable "alb_arn_suffix" {
  type = string
}

variable "backend_target_group_arn_suffixes" {
  description = "Blue and green backend target groups; only the live one has targets."
  type        = list(string)
}

variable "frontend_target_group_arn_suffixes" {
  description = "Blue and green frontend target groups; only the live one has targets."
  type        = list(string)
}

variable "rds_identifier" {
  type = string
}

variable "rds_connections_threshold" {
  description = "About 80% of max_connections for the RDS class (db.m7g.large allows roughly 850). Recheck after a class change."
  type        = number
}

variable "valkey_memory_percent_threshold" {
  description = "Valkey task memory (%) that means the dataset is near its maxmemory ceiling."
  type        = number
}

variable "worker_backlog_threshold" {
  type = number
}

variable "log_group_names" {
  description = "Workload key => CloudWatch log group that holds its log router's own logs."
  type        = map(string)
}

variable "documents_bucket" {
  type = string
}

variable "signoz_instance_id" {
  type = string
}

variable "signoz_alb_arn_suffix" {
  type = string
}

variable "signoz_target_group_arn_suffix" {
  type = string
}

variable "certificate_arn" {
  type = string
}
