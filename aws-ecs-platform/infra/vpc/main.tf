module "application_network" {
  source             = "./network"
  name               = var.name
  cidr               = var.application_vpc_cidr
  availability_zones = var.availability_zones
  private_subnets    = true
  nat_gateway        = true
}

module "observability_network" {
  source             = "./network"
  name               = "${var.name}-observability"
  cidr               = var.observability_vpc_cidr
  availability_zones = var.availability_zones
  private_subnets    = false
  nat_gateway        = false
}
