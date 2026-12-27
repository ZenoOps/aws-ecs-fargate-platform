locals {
  name          = var.name
  all_workloads = var.workload_sizing
  workloads     = var.workload_sizing
  scalable = {
    for name, size in local.workloads : name => size if name != "valkey"
  }
}

data "aws_caller_identity" "current_account" {}

resource "aws_ecs_cluster" "main" {
  name = local.name
  setting {
    name  = "containerInsights"
    value = "enhanced"
  }
}

resource "aws_ecs_cluster_capacity_providers" "fargate" {
  cluster_name       = aws_ecs_cluster.main.name
  capacity_providers = ["FARGATE"]
  default_capacity_provider_strategy {
    capacity_provider = "FARGATE"
    weight            = 1
  }
}

resource "aws_cloudwatch_log_group" "service" {
  for_each          = toset(concat(keys(local.all_workloads), ["bootstrap", "migrator", "litellm-migrator"]))
  name              = "/platform/${local.name}/${each.key}"
  retention_in_days = 14
}

resource "aws_service_discovery_private_dns_namespace" "services" {
  name = "${local.name}.internal"
  vpc  = var.vpc_id
}

resource "aws_service_discovery_service" "valkey" {
  name = "cache"
  dns_config {
    namespace_id   = aws_service_discovery_private_dns_namespace.services.id
    routing_policy = "MULTIVALUE"
    dns_records {
      ttl  = 10
      type = "A"
    }
  }
}
