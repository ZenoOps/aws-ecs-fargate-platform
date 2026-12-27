output "vpc_id" {
  value = module.application_network.vpc_id
}

output "cidr" {
  value = module.application_network.cidr
}

output "public_subnet_ids" {
  value = module.application_network.public_subnet_ids
}

output "application_subnet_ids" {
  value      = module.application_network.application_subnet_ids
  depends_on = [aws_vpc_endpoint.interface, aws_vpc_endpoint.s3, aws_route.to_observability]
}

output "data_subnet_ids" {
  value = module.application_network.data_subnet_ids
}

output "application_route_table_ids" {
  value = module.application_network.application_route_table_ids
}

output "nat_gateway_ids" {
  value = module.application_network.nat_gateway_ids
}

output "nat_public_ips" {
  description = "Outbound IPs per zone; give all of them to any provider that allowlists source IPs."
  value       = module.application_network.nat_public_ips
}

output "observability_vpc_id" {
  value = module.observability_network.vpc_id
}

output "observability_public_subnet_ids" {
  value      = module.observability_network.public_subnet_ids
  depends_on = [module.observability_network]
}

output "workload_security_group_ids" {
  value = {
    for name, group in aws_security_group.workload : name => group.id
  }
}

output "alb_security_group_id" {
  value = aws_security_group.alb.id
}

output "database_security_group_id" {
  value = aws_security_group.database.id
}

output "efs_security_group_id" {
  value = aws_security_group.efs.id
}

output "interface_endpoint_ids" {
  value = {
    for name, endpoint in aws_vpc_endpoint.interface : name => endpoint.id
  }
}

output "s3_endpoint_type" {
  value = aws_vpc_endpoint.s3.vpc_endpoint_type
}
