resource "aws_security_group" "workload" {
  for_each    = toset(concat(var.workload_names, ["bootstrap", "migrator"]))
  name        = "${var.name}-${each.key}"
  description = "Platform ${each.key} tasks"
  vpc_id      = module.application_network.vpc_id
}

resource "aws_security_group" "endpoints" {
  name   = "${var.name}-endpoints"
  vpc_id = module.application_network.vpc_id
}

resource "aws_security_group" "alb" {
  name   = "${var.name}-alb"
  vpc_id = module.application_network.vpc_id
}

resource "aws_security_group" "database" {
  name   = "${var.name}-database"
  vpc_id = module.application_network.vpc_id
}

resource "aws_security_group" "efs" {
  name   = "${var.name}-efs"
  vpc_id = module.application_network.vpc_id
}

locals {
  private_connections = {
    backend_valkey = {
      from = "backend"
      to   = "valkey"
      port = 6379
    }
    worker_valkey = {
      from = "worker"
      to   = "valkey"
      port = 6379
    }
    migrator_valkey = {
      from = "migrator"
      to   = "valkey"
      port = 6379
    }
    backend_litellm = {
      from = "backend"
      to   = "litellm"
      port = 4000
    }
    worker_litellm = {
      from = "worker"
      to   = "litellm"
      port = 4000
    }
    backend_document = {
      from = "backend"
      to   = "collabora"
      port = 9980
    }
    worker_document = {
      from = "worker"
      to   = "collabora"
      port = 9980
    }
    probe_backend = {
      from = "migrator"
      to   = "backend"
      port = 8000
    }
    probe_litellm = {
      from = "migrator"
      to   = "litellm"
      port = 4000
    }
    probe_document = {
      from = "migrator"
      to   = "collabora"
      port = 9980
    }
    probe_frontend = {
      from = "migrator"
      to   = "frontend"
      port = 4173
    }
    backend_internal = {
      from = "backend"
      to   = "backend"
      port = 8000
    }
    worker_internal = {
      from = "worker"
      to   = "backend"
      port = 8000
    }
  }
}

resource "aws_vpc_security_group_ingress_rule" "private" {
  for_each                     = local.private_connections
  security_group_id            = aws_security_group.workload[each.value.to].id
  referenced_security_group_id = aws_security_group.workload[each.value.from].id
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port
}

resource "aws_vpc_security_group_egress_rule" "private" {
  for_each                     = local.private_connections
  security_group_id            = aws_security_group.workload[each.value.from].id
  referenced_security_group_id = aws_security_group.workload[each.value.to].id
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port
}

resource "aws_vpc_security_group_egress_rule" "https" {
  for_each          = aws_security_group.workload
  security_group_id = each.value.id
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "endpoints" {
  for_each                     = aws_security_group.workload
  security_group_id            = aws_security_group.endpoints.id
  referenced_security_group_id = each.value.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}

resource "aws_vpc_security_group_ingress_rule" "database" {
  for_each                     = toset(["backend", "worker", "litellm", "bootstrap", "migrator"])
  security_group_id            = aws_security_group.database.id
  referenced_security_group_id = aws_security_group.workload[each.key].id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_vpc_security_group_egress_rule" "database" {
  for_each                     = toset(["backend", "worker", "litellm", "bootstrap", "migrator"])
  security_group_id            = aws_security_group.workload[each.key].id
  referenced_security_group_id = aws_security_group.database.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_vpc_security_group_ingress_rule" "efs" {
  security_group_id            = aws_security_group.efs.id
  referenced_security_group_id = aws_security_group.workload["valkey"].id
  ip_protocol                  = "tcp"
  from_port                    = 2049
  to_port                      = 2049
}

resource "aws_vpc_security_group_egress_rule" "efs" {
  security_group_id            = aws_security_group.workload["valkey"].id
  referenced_security_group_id = aws_security_group.efs.id
  ip_protocol                  = "tcp"
  from_port                    = 2049
  to_port                      = 2049
}

resource "aws_vpc_security_group_ingress_rule" "backend" {
  security_group_id            = aws_security_group.workload["backend"].id
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = 8000
  to_port                      = 8000
}

resource "aws_vpc_security_group_egress_rule" "alb" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.workload["backend"].id
  ip_protocol                  = "tcp"
  from_port                    = 8000
  to_port                      = 8000
}

resource "aws_vpc_security_group_ingress_rule" "frontend" {
  security_group_id            = aws_security_group.workload["frontend"].id
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = 4173
  to_port                      = 4173
}

resource "aws_vpc_security_group_egress_rule" "alb_frontend" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.workload["frontend"].id
  ip_protocol                  = "tcp"
  from_port                    = 4173
  to_port                      = 4173
}

resource "aws_vpc_security_group_egress_rule" "otlp" {
  for_each          = toset(var.workload_names)
  security_group_id = aws_security_group.workload[each.key].id
  ip_protocol       = "tcp"
  from_port         = 4317
  to_port           = 4318
  cidr_ipv4         = var.observability_vpc_cidr
}
