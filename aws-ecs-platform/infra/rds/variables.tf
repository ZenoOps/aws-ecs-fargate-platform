variable "data_deletion_protection" {
  type = bool
}

variable "name" {
  type = string
}

variable "rds_instance_class" {
  type = string
}

variable "rds_max_storage_gib" {
  type = number
}

variable "rds_storage_gib" {
  type = number
}

variable "security_group_id" {
  type = string
}

variable "subnet_ids" {
  type = list(string)
}
