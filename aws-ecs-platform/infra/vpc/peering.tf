resource "aws_vpc_peering_connection" "observability" {
  vpc_id      = module.application_network.vpc_id
  peer_vpc_id = module.observability_network.vpc_id
  auto_accept = true
  tags = {
    Name = "${var.name}-observability"
  }
  requester {
    allow_remote_vpc_dns_resolution = true
  }
  accepter {
    allow_remote_vpc_dns_resolution = true
  }
}

resource "aws_route" "to_observability" {
  for_each                  = module.application_network.application_route_table_ids
  route_table_id            = each.value
  destination_cidr_block    = var.observability_vpc_cidr
  vpc_peering_connection_id = aws_vpc_peering_connection.observability.id
}

resource "aws_route" "from_observability" {
  route_table_id            = module.observability_network.public_route_table_id
  destination_cidr_block    = var.application_vpc_cidr
  vpc_peering_connection_id = aws_vpc_peering_connection.observability.id
}
