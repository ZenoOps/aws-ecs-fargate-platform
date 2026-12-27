data "aws_caller_identity" "current_account" {}

locals {
  admin_create_user_config = { allow_admin_create_user_only = true }
}

module "cognito_user_pool" {
  source  = "lgallard/cognito-user-pool/aws"
  version = "3.1.6"

  user_pool_name           = "${var.name}-users"
  user_pool_tier           = "ESSENTIALS"
  alias_attributes         = ["email", "preferred_username"]
  auto_verified_attributes = ["email"]
  deletion_protection      = var.data_deletion_protection ? "ACTIVE" : "INACTIVE"
  ignore_schema_changes    = true

  admin_create_user_config = local.admin_create_user_config
  username_configuration   = { case_sensitive = false }
  recovery_mechanisms      = [{ name = "verified_email", priority = 1 }]

  password_policy = {
    minimum_length                   = 12
    require_lowercase                = true
    require_uppercase                = true
    require_numbers                  = true
    require_symbols                  = true
    temporary_password_validity_days = 7
    password_history_size            = 0
  }

  schemas = [
    {
      name                     = "email"
      attribute_data_type      = "String"
      required                 = true
      mutable                  = true
      developer_only_attribute = false
    },
    {
      name                     = "name"
      attribute_data_type      = "String"
      required                 = true
      mutable                  = true
      developer_only_attribute = false
    },
    {
      name                     = "preferred_username"
      attribute_data_type      = "String"
      required                 = false
      mutable                  = true
      developer_only_attribute = false
    }
  ]

  email_configuration = { email_sending_account = "COGNITO_DEFAULT" }
  tags                = var.tags
}

resource "aws_cognito_user_pool_client" "application" {
  name         = "${var.name}-app"
  user_pool_id = module.cognito_user_pool.id

  generate_secret                      = true
  allowed_oauth_flows_user_pool_client = true
  allowed_oauth_flows                  = ["code"]
  allowed_oauth_scopes                 = ["openid", "email", "profile"]
  supported_identity_providers         = ["COGNITO"]
  callback_urls                        = ["https://${var.application_domain}/api/auth/oidc/callback"]
  logout_urls                          = ["https://${var.application_domain}"]
  explicit_auth_flows                  = ["ALLOW_USER_SRP_AUTH", "ALLOW_USER_PASSWORD_AUTH", "ALLOW_REFRESH_TOKEN_AUTH"]
  enable_token_revocation              = true
  prevent_user_existence_errors        = "ENABLED"

  access_token_validity  = 60
  id_token_validity      = 60
  refresh_token_validity = 30
  token_validity_units {
    access_token  = "minutes"
    id_token      = "minutes"
    refresh_token = "days"
  }
}

resource "aws_cognito_user_pool_domain" "login" {
  domain                = var.cognito_domain_prefix != null ? var.cognito_domain_prefix : "${var.name}-${data.aws_caller_identity.current_account.account_id}"
  user_pool_id          = module.cognito_user_pool.id
  managed_login_version = 2
}

resource "aws_cognito_managed_login_branding" "login" {
  user_pool_id = module.cognito_user_pool.id
  client_id    = aws_cognito_user_pool_client.application.id
  settings     = jsonencode(jsondecode(file("${path.module}/branding/settings.json")))

  asset {
    category   = "FORM_LOGO"
    color_mode = "LIGHT"
    extension  = "PNG"
    bytes      = filebase64("${path.module}/branding/logo.png")
  }

  asset {
    category   = "PAGE_BACKGROUND"
    color_mode = "LIGHT"
    extension  = "PNG"
    bytes      = filebase64("${path.module}/branding/background.png")
  }

  depends_on = [aws_cognito_user_pool_domain.login]
}

resource "aws_cognito_user_group" "application_groups" {
  for_each     = toset(["customers"])
  name         = each.key
  user_pool_id = module.cognito_user_pool.id
}

resource "aws_secretsmanager_secret" "client" {
  name                    = "${var.name}/cognito-client"
  recovery_window_in_days = 7
}

resource "aws_secretsmanager_secret_version" "client" {
  secret_id = aws_secretsmanager_secret.client.id
  secret_string = jsonencode({
    client_secret = aws_cognito_user_pool_client.application.client_secret
  })
}
