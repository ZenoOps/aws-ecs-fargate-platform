locals {
  ecs_service_assume_role = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ecs.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role" "blue_green_load_balancer" {
  name               = "${local.name}-blue-green-lb"
  assume_role_policy = local.ecs_service_assume_role
}

resource "aws_iam_role_policy_attachment" "blue_green_load_balancer" {
  role       = aws_iam_role.blue_green_load_balancer.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonECSInfrastructureRolePolicyForLoadBalancers"
}

resource "aws_iam_role" "blue_green_hook" {
  name               = "${local.name}-blue-green-hook"
  assume_role_policy = local.ecs_service_assume_role
}

resource "aws_iam_role_policy" "blue_green_hook" {
  role = aws_iam_role.blue_green_hook.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["lambda:InvokeFunction"]
      Resource = aws_lambda_function.blue_green_check.arn
    }]
  })
}

resource "aws_iam_role" "blue_green_check" {
  name = "${local.name}-blue-green-check"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "blue_green_check_vpc" {
  role       = aws_iam_role.blue_green_check.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

resource "aws_iam_role_policy" "blue_green_check" {
  role = aws_iam_role.blue_green_check.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["ecs:DescribeServices", "ecs:DescribeServiceRevisions"]
        Resource = "*"
      },
      {
        Effect    = "Allow"
        Action    = ["ecs:ListTasks", "ecs:DescribeTasks"]
        Resource  = "*"
        Condition = { ArnEquals = { "ecs:cluster" = aws_ecs_cluster.main.arn } }
      }
    ]
  })
}

data "archive_file" "blue_green_check" {
  type = "zip"
  source {
    content  = file("${path.root}/lambda/blue_green_check.py")
    filename = "blue_green_check.py"
  }
  output_path = "${path.root}/.artifacts/blue-green-check.zip"
}

resource "aws_cloudwatch_log_group" "blue_green_check" {
  name              = "/aws/lambda/${local.name}-blue-green-check"
  retention_in_days = 30
}

resource "aws_lambda_function" "blue_green_check" {
  function_name    = "${local.name}-blue-green-check"
  role             = aws_iam_role.blue_green_check.arn
  runtime          = "python3.13"
  handler          = "blue_green_check.handler"
  filename         = data.archive_file.blue_green_check.output_path
  source_code_hash = data.archive_file.blue_green_check.output_base64sha256
  timeout          = 60
  memory_size      = 128
  vpc_config {
    subnet_ids         = values(var.application_subnet_ids)
    security_group_ids = [var.workload_security_group_ids["migrator"]]
  }
  environment {
    variables = {
      CLUSTER_ARN    = aws_ecs_cluster.main.arn
      MAX_ATTEMPTS   = "40"
      CALLBACK_DELAY = "15"
      HEALTH_CHECKS = jsonencode({
        "${local.name}-backend"  = { port = 8000, path = "/health" }
        "${local.name}-frontend" = { port = 4173, path = "/login" }
      })
    }
  }
  depends_on = [aws_iam_role_policy_attachment.blue_green_check_vpc, aws_cloudwatch_log_group.blue_green_check]
}
