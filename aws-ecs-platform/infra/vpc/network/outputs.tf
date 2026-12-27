output "vpc_id" {
  value = aws_vpc.network.id
}

output "cidr" {
  value = var.cidr
}

output "public_subnet_ids" {
  value = {
    for az, subnet in aws_subnet.public : az => subnet.id
  }
}

output "application_subnet_ids" {
  value = {
    for az, subnet in aws_subnet.application : az => subnet.id
  }
}

output "data_subnet_ids" {
  value = {
    for az, subnet in aws_subnet.data : az => subnet.id
  }
}

output "application_route_table_ids" {
  value = {
    for az, rt in aws_route_table.application : az => rt.id
  }
}

output "nat_gateway_ids" {
  value = {
    for az, nat in aws_nat_gateway.outbound : az => nat.id
  }
}

output "nat_public_ips" {
  value = {
    for az, eip in aws_eip.nat : az => eip.public_ip
  }
}

output "public_route_table_id" {
  value = aws_route_table.public.id
}

output "internet_gateway_id" {
  value = aws_internet_gateway.internet.id
}
