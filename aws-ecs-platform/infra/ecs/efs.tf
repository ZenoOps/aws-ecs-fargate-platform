resource "aws_efs_file_system" "valkey" {
  creation_token  = "${local.name}-valkey"
  encrypted       = true
  throughput_mode = "elastic"
  tags = {
    Name = "${local.name}-valkey"
  }
}

resource "aws_efs_mount_target" "valkey" {
  for_each        = var.application_subnet_ids
  file_system_id  = aws_efs_file_system.valkey.id
  subnet_id       = each.value
  security_groups = [var.efs_security_group_id]
}

resource "aws_efs_access_point" "valkey" {
  file_system_id = aws_efs_file_system.valkey.id
  posix_user {
    uid = 999
    gid = 999
  }
  root_directory {
    path = "/valkey"
    creation_info {
      owner_uid   = 999
      owner_gid   = 999
      permissions = "0700"
    }
  }
}

resource "aws_efs_backup_policy" "valkey" {
  file_system_id = aws_efs_file_system.valkey.id
  backup_policy {
    status = "ENABLED"
  }
}

resource "aws_efs_file_system_policy" "valkey" {
  file_system_id = aws_efs_file_system.valkey.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Deny"
        Principal = "*"
        Action    = "elasticfilesystem:*"
        Resource  = aws_efs_file_system.valkey.arn
        Condition = {
          Bool = {
            "aws:SecureTransport" = "false"
          }
        }
      },
      {
        Effect = "Allow"
        Principal = {
          AWS = aws_iam_role.task["valkey"].arn
        }
        Action   = ["elasticfilesystem:ClientMount", "elasticfilesystem:ClientWrite"]
        Resource = aws_efs_file_system.valkey.arn
        Condition = {
          StringEquals = {
            "elasticfilesystem:AccessPointArn" = aws_efs_access_point.valkey.arn
          }
        }
      }
    ]
  })
}
