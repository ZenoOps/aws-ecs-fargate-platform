variable "application_domain" {
  type = string
}

variable "data_deletion_protection" {
  type = bool
}

variable "hosted_zone_id" {
  type = string
}

variable "name" {
  type = string
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "security_group_id" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "certificate_arn" {
  description = "Shared ACM certificate created and validated in the bootstrap stage."
  type        = string
}

variable "access_logs_bucket" {
  description = "S3 bucket for the application ALB's access logs (prefix app/), created in the bootstrap stage."
  type        = string
}
