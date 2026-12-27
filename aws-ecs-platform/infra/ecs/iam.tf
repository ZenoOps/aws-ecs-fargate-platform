locals {
  ecs_assume_role = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ecs-tasks.amazonaws.com"
      }
      Action = "sts:AssumeRole"
      Condition = {
        StringEquals = {
          "aws:SourceAccount" = data.aws_caller_identity.current_account.account_id
        }
        ArnLike = {
          "aws:SourceArn" = "arn:aws:ecs:${var.aws_region}:${data.aws_caller_identity.current_account.account_id}:*"
        }
      }
    }]
  })
  additional_secret_resources = distinct([for arn in values(var.additional_application_secret_arns) : join(":", slice(split(":", arn), 0, 7))])
}

resource "aws_iam_role" "execution" {
  name               = "${local.name}-execution"
  assume_role_policy = local.ecs_assume_role
}

resource "aws_iam_role_policy_attachment" "execution" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "execution_secrets" {
  role = aws_iam_role.execution.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = concat([for secret in values(var.runtime_secrets) : secret.arn], [var.rds_admin_secret_arn], local.additional_secret_resources)
    }]
  })
}

resource "aws_iam_role" "task" {
  for_each           = toset(concat(keys(local.all_workloads), ["bootstrap", "migrator"]))
  name               = "${local.name}-${each.key}-task"
  assume_role_policy = local.ecs_assume_role
}

resource "aws_iam_role_policy" "execute_command" {
  for_each = local.workloads
  role     = aws_iam_role.task[each.key].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "ssmmessages:CreateControlChannel", "ssmmessages:CreateDataChannel",
        "ssmmessages:OpenControlChannel", "ssmmessages:OpenDataChannel",
      ]
      Resource = "*"
    }]
  })
}

resource "aws_iam_role_policy" "documents" {
  for_each = toset(["backend", "worker"])
  role     = aws_iam_role.task[each.key].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:ListBucket", "s3:GetBucketLocation"]
        Resource = var.documents_bucket.arn
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts"]
        Resource = "${var.documents_bucket.arn}/*"
      }
    ]
  })
}

resource "aws_iam_role_policy" "efs" {
  role = aws_iam_role.task["valkey"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["elasticfilesystem:ClientMount", "elasticfilesystem:ClientWrite"]
      Resource = aws_efs_file_system.valkey.arn
      Condition = {
        StringEquals = {
          "elasticfilesystem:AccessPointArn" = aws_efs_access_point.valkey.arn
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "bootstrap" {
  role = aws_iam_role.task["bootstrap"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue"]
        Resource = concat([var.rds_admin_secret_arn], [for secret in values(var.runtime_secrets) : secret.arn])
      },
      {
        Effect   = "Allow"
        Action   = ["secretsmanager:PutSecretValue"]
        Resource = [for name, secret in var.runtime_secrets : secret.arn if name != "application"]
      }
    ]
  })
}

resource "aws_iam_role_policy" "worker_operations" {
  role = aws_iam_role.task["worker"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["ecs:GetTaskProtection", "ecs:UpdateTaskProtection"]
        Resource = "arn:aws:ecs:${var.aws_region}:${data.aws_caller_identity.current_account.account_id}:task/${local.name}/*"
      },
      {
        Effect   = "Allow"
        Action   = ["cloudwatch:PutMetricData"]
        Resource = "*"
        Condition = {
          StringEquals = {
            "cloudwatch:namespace" = "Platform/App"
          }
        }
      }
    ]
  })
}

resource "aws_iam_role_policy" "migrator_secrets" {
  role = aws_iam_role.task["migrator"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = [var.runtime_secrets["backend-database"].arn]
    }]
  })
}
