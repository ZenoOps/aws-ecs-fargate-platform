variable "name" {
  type = string
}

variable "aws_region" {
  type = string
}

variable "application_domain" {
  type = string
}

variable "data_deletion_protection" {
  type = bool
}

variable "cognito_domain_prefix" {
  type = string
}

variable "tags" {
  type = map(string)
}
