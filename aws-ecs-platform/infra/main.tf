data "terraform_remote_state" "bootstrap" {
  backend = "s3"
  config = {
    bucket  = var.bootstrap_state_bucket
    key     = "terraform-state/ecs-platform/${var.environment}/bootstrap.tfstate"
    region  = var.aws_region
    encrypt = true
  }
  lifecycle {
    postcondition {
      condition = try(
        self.outputs.foundation.stack == "${var.project}-${var.environment}" &&
        self.outputs.foundation.region == var.aws_region,
        false
      )
      error_message = "Apply the matching Platform bootstrap stage before planning the final stage."
    }
  }
}

locals {
  foundation = data.terraform_remote_state.bootstrap.outputs.foundation
  name       = "${var.project}-${var.environment}"
  tags       = local.foundation.tags
  template = {
    image_tag = "terraform-template"
  }
  template_image_uris = {
    for name, url in data.terraform_remote_state.bootstrap.outputs.ecr_repositories : name => "${url}:${local.template.image_tag}"
  }
}

module "edge" {
  source                   = "./edge"
  access_logs_bucket       = local.foundation.alb_logs_bucket
  application_domain       = local.foundation.application_domain
  certificate_arn          = local.foundation.certificate_arn
  data_deletion_protection = local.foundation.data_deletion_protection
  hosted_zone_id           = local.foundation.hosted_zone_id
  name                     = local.name
  public_subnet_ids        = values(local.foundation.vpc.public_subnet_ids)
  security_group_id        = local.foundation.vpc.alb_security_group_id
  vpc_id                   = local.foundation.vpc.id
}

module "ecs" {
  source = "./ecs"
  additional_application_secret_arns = merge(var.additional_application_secret_arns, {
    OIDC_CLIENT_SECRET = local.foundation.cognito.client_secret_selector
  })
  alert_email                           = var.alert_email
  application_secret_keys               = var.application_secret_keys
  application_subnet_ids                = local.foundation.vpc.application_subnet_ids
  aws_region                            = var.aws_region
  cpu_targets                           = var.cpu_targets
  documents_bucket                      = local.foundation.buckets["documents"]
  efs_security_group_id                 = local.foundation.vpc.efs_security_group_id
  environment                           = var.environment
  template_image_uris                   = local.template_image_uris
  memory_target                         = var.memory_target
  name                                  = local.name
  rds_address                           = local.foundation.database.address
  rds_admin_secret_arn                  = local.foundation.database.admin_secret_arn
  runtime_secrets                       = local.foundation.runtime_secrets
  signoz_private_ip                     = local.foundation.signoz.private_ip
  backend_blue_target_group_arn         = module.edge.backend_blue_target_group_arn
  backend_green_target_group_arn        = module.edge.backend_green_target_group_arn
  backend_production_listener_rule_arn  = module.edge.backend_production_listener_rule_arn
  frontend_blue_target_group_arn        = module.edge.frontend_blue_target_group_arn
  frontend_green_target_group_arn       = module.edge.frontend_green_target_group_arn
  frontend_production_listener_rule_arn = module.edge.frontend_production_listener_rule_arn
  blue_green_bake_time_minutes          = var.blue_green_bake_time_minutes
  valkey_maxmemory_mb                   = var.valkey_maxmemory_mb
  vpc_id                                = local.foundation.vpc.id
  workload_security_group_ids           = local.foundation.vpc.workload_security_group_ids
  workload_sizing                       = var.workload_sizing
}


module "alarms" {
  source                             = "./alarms"
  name                               = local.name
  aws_region                         = var.aws_region
  topic_arn                          = module.ecs.operations_topic_arn
  cluster_name                       = module.ecs.cluster_name
  services                           = { for key, service in module.ecs.services : key => service.name }
  alb_arn_suffix                     = module.edge.alb_arn_suffix
  backend_target_group_arn_suffixes  = values(module.edge.backend_target_group_arn_suffixes)
  frontend_target_group_arn_suffixes = values(module.edge.frontend_target_group_arn_suffixes)
  rds_identifier                     = local.foundation.database.identifier
  rds_connections_threshold          = 680
  valkey_memory_percent_threshold    = floor(var.valkey_maxmemory_mb * 0.8 * 100 / var.workload_sizing.valkey.memory)
  worker_backlog_threshold           = var.worker_backlog_alarm_threshold
  log_group_names                    = module.ecs.log_group_names
  documents_bucket                   = local.foundation.buckets["documents"].id
  signoz_instance_id                 = local.foundation.signoz.instance_id
  signoz_alb_arn_suffix              = local.foundation.signoz.alb_arn_suffix
  signoz_target_group_arn_suffix     = local.foundation.signoz.target_group_arn_suffix
  certificate_arn                    = local.foundation.certificate_arn
}
