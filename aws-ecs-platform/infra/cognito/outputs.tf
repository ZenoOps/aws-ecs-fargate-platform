output "user_pool_id" {
  value = module.cognito_user_pool.id
}

output "app_client_id" {
  value = aws_cognito_user_pool_client.application.id
}

output "login_domain" {
  value = "https://${aws_cognito_user_pool_domain.login.domain}.auth.${var.aws_region}.amazoncognito.com"
}

output "callback_urls" {
  value = aws_cognito_user_pool_client.application.callback_urls
}

output "logout_urls" {
  value = aws_cognito_user_pool_client.application.logout_urls
}

output "self_signup_enabled" {
  value = !local.admin_create_user_config.allow_admin_create_user_only
}

output "client_secret_selector" {
  value      = "${aws_secretsmanager_secret.client.arn}:client_secret::"
  depends_on = [aws_secretsmanager_secret_version.client]
}

output "environment" {
  value = {
    OIDC_CLIENT_ID                         = aws_cognito_user_pool_client.application.id
    OIDC_ISSUER_URL                        = "https://${module.cognito_user_pool.endpoint}/.well-known/openid-configuration"
    OIDC_REDIRECT_URI                      = "https://${var.application_domain}/api/auth/oidc/callback"
    OIDC_ALLOWED_REDIRECT_URLS             = "https://${var.application_domain}"
    OIDC_POST_LOGOUT_REDIRECT_FALLBACK_URI = "https://${var.application_domain}"
    OIDC_LOGOUT_REDIRECT_PARAM             = "logout_uri"
    OIDC_GROUPS_CLAIM_KEY_NAME             = "cognito:groups"
    OIDC_SCOPES                            = "openid,email,profile"
  }
  depends_on = [aws_cognito_managed_login_branding.login]
}
