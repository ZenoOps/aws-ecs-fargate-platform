output "identifier" {
  value = aws_db_instance.postgresql.identifier
}

output "address" {
  value = aws_db_instance.postgresql.address
}

output "admin_secret_arn" {
  value = aws_db_instance.postgresql.master_user_secret[0].secret_arn
}

output "runtime_secrets" {
  value = {
    for name, secret in aws_secretsmanager_secret.runtime : name => {
      arn = secret.arn
    }
  }
}

output "configuration" {
  value = {
    instance_class      = aws_db_instance.postgresql.instance_class
    multi_az            = aws_db_instance.postgresql.multi_az
    publicly_accessible = aws_db_instance.postgresql.publicly_accessible
    storage_encrypted   = aws_db_instance.postgresql.storage_encrypted
  }
}
