variable "application_vpc_cidr" {
  type = string
}

variable "availability_zones" {
  type = list(string)
}

variable "aws_region" {
  type = string
}

variable "name" {
  type = string
}

variable "observability_vpc_cidr" {
  type = string
}

variable "workload_names" {
  type = list(string)
}
