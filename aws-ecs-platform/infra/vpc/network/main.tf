locals {
  zones = {
    for i, az in var.availability_zones : az => i
  }
  private = var.private_subnets ? local.zones : {}
}

resource "aws_vpc" "network" {
  cidr_block           = var.cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags = {
    Name = "${var.name}-vpc"
  }
}

resource "aws_internet_gateway" "internet" {
  vpc_id = aws_vpc.network.id
  tags = {
    Name = "${var.name}-igw"
  }
}

resource "aws_subnet" "public" {
  for_each                = local.zones
  vpc_id                  = aws_vpc.network.id
  availability_zone       = each.key
  cidr_block              = cidrsubnet(var.cidr, 8, each.value)
  map_public_ip_on_launch = false
  tags = {
    Name = "${var.name}-public-${each.key}"
  }
}

resource "aws_subnet" "application" {
  for_each          = local.private
  vpc_id            = aws_vpc.network.id
  availability_zone = each.key
  cidr_block        = cidrsubnet(var.cidr, 8, 10 + each.value)
  tags = {
    Name = "${var.name}-application-${each.key}"
  }
}

resource "aws_subnet" "data" {
  for_each          = local.private
  vpc_id            = aws_vpc.network.id
  availability_zone = each.key
  cidr_block        = cidrsubnet(var.cidr, 8, 20 + each.value)
  tags = {
    Name = "${var.name}-data-${each.key}"
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.network.id
  tags = {
    Name = "${var.name}-public"
  }
}

resource "aws_route" "internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.internet.id
}

resource "aws_route_table_association" "public" {
  for_each       = aws_subnet.public
  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

resource "aws_eip" "nat" {
  for_each = var.nat_gateway ? local.private : {}
  domain   = "vpc"
  tags = {
    Name = "${var.name}-nat-${each.key}"
  }
}

resource "aws_nat_gateway" "outbound" {
  for_each      = var.nat_gateway ? local.private : {}
  allocation_id = aws_eip.nat[each.key].id
  subnet_id     = aws_subnet.public[each.key].id
  depends_on    = [aws_route.internet]
  tags = {
    Name = "${var.name}-nat-${each.key}"
  }
}

resource "aws_route_table" "application" {
  for_each = local.private
  vpc_id   = aws_vpc.network.id
  tags = {
    Name = "${var.name}-application-${each.key}"
  }
}

resource "aws_route" "nat" {
  for_each               = var.nat_gateway ? local.private : {}
  route_table_id         = aws_route_table.application[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.outbound[each.key].id
}

resource "aws_route_table_association" "application" {
  for_each       = aws_subnet.application
  subnet_id      = each.value.id
  route_table_id = aws_route_table.application[each.key].id
}

resource "aws_route_table" "data" {
  vpc_id = aws_vpc.network.id
  tags = {
    Name = "${var.name}-isolated-data"
  }
}

resource "aws_route_table_association" "data" {
  for_each       = aws_subnet.data
  subnet_id      = each.value.id
  route_table_id = aws_route_table.data.id
}
