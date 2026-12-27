locals {
  name = "${var.project}-${var.environment}"
  tags = merge(var.tags, {
    Project     = var.project
    Environment = var.environment
    ManagedBy   = "Terraform"
    Stack       = "ecs-platform"
  })
}

module "vpc" {
  source                 = "../vpc"
  application_vpc_cidr   = var.application_vpc_cidr
  availability_zones     = var.availability_zones
  aws_region             = var.aws_region
  name                   = local.name
  observability_vpc_cidr = var.observability_vpc_cidr
  workload_names         = ["backend", "worker", "litellm", "collabora", "valkey", "frontend"]
}

module "ecr" {
  source = "../ecr"
  name   = local.name
}

module "s3" {
  source                 = "../s3"
  alb_log_retention_days = var.alb_log_retention_days
  application_domain     = var.application_domain
  name                   = local.name
}

module "rds" {
  source                   = "../rds"
  data_deletion_protection = var.data_deletion_protection
  name                     = local.name
  rds_instance_class       = var.rds_instance_class
  rds_max_storage_gib      = var.rds_max_storage_gib
  rds_storage_gib          = var.rds_storage_gib
  security_group_id        = module.vpc.database_security_group_id
  subnet_ids               = values(module.vpc.data_subnet_ids)
}

module "cognito" {
  source                   = "../cognito"
  name                     = local.name
  aws_region               = var.aws_region
  application_domain       = var.application_domain
  data_deletion_protection = var.data_deletion_protection
  cognito_domain_prefix    = var.cognito_domain_prefix
  tags                     = local.tags
}

module "certificate" {
  source             = "../certificate"
  application_domain = var.application_domain
  hosted_zone_id     = var.hosted_zone_id
}

module "signoz" {
  source                   = "../signoz"
  access_logs_bucket       = module.s3.alb_logs_bucket
  certificate_arn          = module.certificate.certificate_arn
  application_vpc_cidr     = var.application_vpc_cidr
  hosted_zone_id           = var.hosted_zone_id
  name                     = local.name
  signoz_ami_id            = var.signoz_ami_id
  signoz_domain            = var.signoz_domain
  signoz_instance_type     = var.signoz_instance_type
  signoz_ui_allowed_cidrs  = var.signoz_ui_allowed_cidrs
  signoz_ssh_allowed_cidrs = var.signoz_ssh_allowed_cidrs
  signoz_volume_gib        = var.signoz_volume_gib
  subnet_id                = module.vpc.observability_public_subnet_ids[var.availability_zones[0]]
  public_subnet_ids        = [for zone in var.availability_zones : module.vpc.observability_public_subnet_ids[zone]]
  data_deletion_protection = var.data_deletion_protection
  snapshot_retention_days  = var.signoz_snapshot_retention_days
  vpc_id                   = module.vpc.observability_vpc_id
}
