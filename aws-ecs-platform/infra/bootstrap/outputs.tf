output "foundation" {
  value = {
    stack                    = local.name
    region                   = var.aws_region
    tags                     = local.tags
    application_domain       = var.application_domain
    signoz_domain            = var.signoz_domain
    hosted_zone_id           = var.hosted_zone_id
    data_deletion_protection = var.data_deletion_protection
    certificate_arn          = module.certificate.certificate_arn
    vpc = {
      id                          = module.vpc.vpc_id
      public_subnet_ids           = module.vpc.public_subnet_ids
      application_subnet_ids      = module.vpc.application_subnet_ids
      workload_security_group_ids = module.vpc.workload_security_group_ids
      alb_security_group_id       = module.vpc.alb_security_group_id
      efs_security_group_id       = module.vpc.efs_security_group_id
      observability_vpc_id        = module.vpc.observability_vpc_id
    }
    buckets         = module.s3.buckets
    alb_logs_bucket = module.s3.alb_logs_bucket
    database = {
      identifier       = module.rds.identifier
      address          = module.rds.address
      admin_secret_arn = module.rds.admin_secret_arn
    }
    runtime_secrets = module.rds.runtime_secrets
    cognito = {
      environment            = module.cognito.environment
      client_secret_selector = module.cognito.client_secret_selector
      user_pool_id           = module.cognito.user_pool_id
      app_client_id          = module.cognito.app_client_id
      login_domain           = module.cognito.login_domain
    }
    signoz = {
      instance_id             = module.signoz.instance_id
      private_ip              = module.signoz.private_ip
      ami_id                  = module.signoz.ami_id
      alb_arn_suffix          = module.signoz.alb_arn_suffix
      target_group_arn_suffix = module.signoz.target_group_arn_suffix
      admin_secret_arn        = module.signoz.provisioning_secrets.admin
      slack_secret_arn        = module.signoz.provisioning_secrets.slack_webhook
    }
  }
}

output "application_url" {
  value = "https://${var.application_domain}"
}

output "signoz_url" {
  value = "https://${var.signoz_domain}"
}

output "application_vpc_id" {
  value = module.vpc.vpc_id
}

output "observability_vpc_id" {
  value = module.vpc.observability_vpc_id
}

output "signoz_instance_id" {
  value = module.signoz.instance_id
}

output "signoz_private_ip" {
  value = module.signoz.private_ip
}

output "signoz_public_ip" {
  value = module.signoz.public_ip
}

output "signoz_ami_id" {
  value = module.signoz.ami_id
}

output "documents_bucket" {
  value = module.s3.buckets["documents"].id
}

output "ecr_repositories" {
  value = module.ecr.repositories
}

output "runtime_secret_arns" {
  value = {
    for name, secret in module.rds.runtime_secrets : name => secret.arn
  }
}

output "cognito_user_pool_id" {
  value = module.cognito.user_pool_id
}

output "cognito_app_client_id" {
  value = module.cognito.app_client_id
}

output "cognito_login_domain" {
  value = module.cognito.login_domain
}
