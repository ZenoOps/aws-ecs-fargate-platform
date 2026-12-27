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

variable "application_domain" {
  type    = string
  default = "app.example.com"
  validation {
    condition     = can(regex("^[a-z0-9.-]+\\.[a-z]{2,}$", var.application_domain))
    error_message = "Supply the application hostname without a scheme or path."
  }
}

variable "signoz_domain" {
  type    = string
  default = "observer.app.example.com"
  validation {
    condition     = can(regex("^[a-z0-9.-]+\\.[a-z]{2,}$", var.signoz_domain)) && var.signoz_domain != var.application_domain
    error_message = "Supply a separate SigNoz hostname without a scheme or path."
  }
  validation {
    condition     = can(regex("^[a-z0-9-]+$", trimsuffix(var.signoz_domain, ".${var.application_domain}"))) && endswith(var.signoz_domain, ".${var.application_domain}")
    error_message = "signoz_domain must be a one-level subdomain of application_domain (for example observer.<application_domain>) so the wildcard certificate covers it."
  }
}

variable "hosted_zone_id" {
  description = "Existing public Route 53 zone that contains both hostnames."
  type        = string
  validation {
    condition     = can(regex("^Z[A-Z0-9]+$", var.hosted_zone_id))
    error_message = "Supply an existing Route 53 hosted zone ID."
  }
}

variable "cognito_domain_prefix" {
  description = "Optional unique Cognito login prefix. Defaults to the stack name plus AWS account ID."
  type        = string
  default     = null
  validation {
    condition     = var.cognito_domain_prefix == null || can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.cognito_domain_prefix))
    error_message = "Use a unique 3-63 character Cognito prefix containing lowercase letters, numbers and hyphens."
  }
}

variable "availability_zones" {
  type    = list(string)
  default = ["eu-west-1a", "eu-west-1b"]
  validation {
    condition     = length(var.availability_zones) == 2 && length(distinct(var.availability_zones)) == 2 && alltrue([for az in var.availability_zones : startswith(az, "eu-west-1")])
    error_message = "Choose two different eu-west-1 Availability Zones."
  }
}

variable "application_vpc_cidr" {
  type    = string
  default = "10.20.0.0/16"
  validation {
    condition     = can(cidrnetmask(var.application_vpc_cidr)) && can(regex("/16$", var.application_vpc_cidr))
    error_message = "Supply an IPv4 /16 VPC CIDR for the derived /24 subnets."
  }
}

variable "observability_vpc_cidr" {
  type    = string
  default = "10.30.0.0/16"
  validation {
    condition = can(cidrnetmask(var.observability_vpc_cidr)) && can(regex("/16$", var.observability_vpc_cidr)) && try(
      cidrhost(var.application_vpc_cidr, 0) != cidrhost(var.observability_vpc_cidr, 0), false
    )
    error_message = "The dedicated observability VPC must use a valid, non-overlapping IPv4 CIDR."
  }
}

variable "rds_instance_class" {
  type        = string
  description = "RDS instance class. Starting size for 3,000 concurrent sessions; confirm or resize from the load test."
  default     = "db.m7g.large"
}

variable "rds_storage_gib" {
  type        = number
  description = "Initial RDS storage in GiB"
  default     = 100
}

variable "rds_max_storage_gib" {
  type        = number
  description = "Maximum RDS storage in GiB"
  default     = 500
}

variable "data_deletion_protection" {
  description = "Protect RDS against accidental deletion. Disable explicitly only for an intentional test-stack teardown."
  type        = bool
  default     = true
}

variable "signoz_instance_type" {
  type    = string
  default = "r7g.xlarge"
}

variable "signoz_volume_gib" {
  type    = number
  default = 200
}

variable "signoz_ami_id" {
  description = "Explicit ARM64 Ubuntu 24.04 AMI ID in eu-west-1. No automatic AMI lookup is performed."
  type        = string
  nullable    = false
  validation {
    condition     = can(regex("^ami-([0-9a-f]{8}|[0-9a-f]{17})$", var.signoz_ami_id))
    error_message = "Set signoz_ami_id to your chosen existing AMI ID, such as ami-0123456789abcdef0."
  }
}

variable "tags" {
  type    = map(string)
  default = {}
}

variable "signoz_ui_allowed_cidrs" {
  description = "Administrator IPv4 CIDRs for the new SigNoz HTTPS UI. Empty means use SSM port forwarding until initial admin setup is complete."
  type        = set(string)
  default     = []
  validation {
    condition     = alltrue([for cidr in var.signoz_ui_allowed_cidrs : can(cidrnetmask(cidr))])
    error_message = "Supply valid administrator IPv4 CIDRs."
  }
}

variable "signoz_ssh_allowed_cidrs" {
  description = "Administrator IPv4 CIDRs allowed to SSH (port 22) to the SigNoz host, logging in with EC2 Instance Connect. Empty means no SSH; use SSM Session Manager."
  type        = set(string)
  default     = []
}

variable "alb_log_retention_days" {
  description = "Days to keep access logs from both load balancers in the ALB log bucket."
  type        = number
  default     = 90
  validation {
    condition     = var.alb_log_retention_days >= 1 && floor(var.alb_log_retention_days) == var.alb_log_retention_days
    error_message = "Keep ALB access logs for at least 1 day (whole days)."
  }
}

variable "signoz_snapshot_retention_days" {
  description = "Days to keep each daily SigNoz EBS snapshot (age-based retention)."
  type        = number
  default     = 15
  validation {
    condition     = var.signoz_snapshot_retention_days >= 1 && var.signoz_snapshot_retention_days <= 1000 && floor(var.signoz_snapshot_retention_days) == var.signoz_snapshot_retention_days
    error_message = "Keep SigNoz snapshots for between 1 and 1000 days (whole days)."
  }
}
