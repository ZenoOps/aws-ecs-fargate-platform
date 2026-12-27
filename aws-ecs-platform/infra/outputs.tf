output "application_url" {
  value = "https://${local.foundation.application_domain}"
}
output "signoz_url" {
  value = "https://${local.foundation.signoz_domain}"
}
output "application_vpc_id" {
  value = local.foundation.vpc.id
}
output "observability_vpc_id" {
  value = local.foundation.vpc.observability_vpc_id
}
output "signoz_instance_id" {
  value = local.foundation.signoz.instance_id
}
output "signoz_private_ip" {
  value = local.foundation.signoz.private_ip
}
output "signoz_ami_id" {
  value = local.foundation.signoz.ami_id
}
output "documents_bucket" {
  value = local.foundation.buckets["documents"].id
}
output "ecr_repositories" {
  value = data.terraform_remote_state.bootstrap.outputs.ecr_repositories
}
output "runtime_secret_arns" {
  value = {
    for name, secret in local.foundation.runtime_secrets : name => secret.arn
  }
}
output "operations_topic_arn" {
  value = module.ecs.operations_topic_arn
}

output "resource_dashboard_url" {
  description = "CloudWatch dashboard: CPU and memory of every ECS service, RDS and the SigNoz host."
  value       = "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}#dashboards/dashboard/${module.alarms.dashboard_name}"
}

output "cognito_user_pool_id" {
  value = local.foundation.cognito.user_pool_id
}

output "cognito_app_client_id" {
  value = local.foundation.cognito.app_client_id
}

output "cognito_login_domain" {
  value = local.foundation.cognito.login_domain
}

output "deployment" {
  description = "Non-secret release manifest read by the workflow's release steps and scripts/run_task.sh."
  value = {
    region          = var.aws_region
    stack           = local.name
    cluster         = module.ecs.cluster_arn
    topic           = module.ecs.operations_topic_arn
    bake_minutes    = var.blue_green_bake_time_minutes
    template        = local.template
    subnets         = values(local.foundation.vpc.application_subnet_ids)
    security_groups = local.foundation.vpc.workload_security_group_ids
    services = {
      for name, service in module.ecs.services : name => {
        arn             = service.id
        name            = service.name
        task_definition = module.ecs.task_definitions[name]
        minimum         = var.workload_sizing[name].minimum
        maximum         = var.workload_sizing[name].maximum
      }
    }
    tasks = module.ecs.one_off_tasks
  }
  precondition {
    condition     = length(setintersection(var.application_secret_keys, module.ecs.reserved_setting_names)) == 0
    error_message = "application_secret_keys repeats names the stack sets itself: ${join(", ", sort(tolist(setintersection(var.application_secret_keys, module.ecs.reserved_setting_names))))}. Remove them from application_secret_keys."
  }
}

output "runtime_deployer_policy_arn" {
  value = module.ecs.runtime_deployer_policy_arn
}

