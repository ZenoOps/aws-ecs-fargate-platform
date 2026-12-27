variable "application_vpc_cidr" {
  type = string
}

variable "hosted_zone_id" {
  type = string
}

variable "name" {
  type = string
}

variable "signoz_ami_id" {
  type     = string
  nullable = false
}

variable "signoz_domain" {
  type = string
}

variable "signoz_instance_type" {
  type = string
}

variable "signoz_ui_allowed_cidrs" {
  type = set(string)
}

variable "signoz_ssh_allowed_cidrs" {
  type = set(string)
}

variable "signoz_volume_gib" {
  type = number
}

variable "subnet_id" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "public_subnet_ids" {
  description = "Observability public subnets in two AZs for the SigNoz load balancer."
  type        = list(string)
}

variable "data_deletion_protection" {
  type = bool
}

variable "certificate_arn" {
  description = "Validated shared ACM certificate (application and SigNoz hostnames)."
  type        = string
}

variable "snapshot_retention_days" {
  type = number
}

variable "access_logs_bucket" {
  description = "S3 bucket for the SigNoz ALB's access logs (prefix signoz/)."
  type        = string
}
