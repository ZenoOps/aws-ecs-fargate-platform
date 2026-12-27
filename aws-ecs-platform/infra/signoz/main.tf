locals {
  snapshot_tag = "${var.name}-signoz"
  signoz_assets = merge(
    {
      "docker-compose.yml" = file("${path.module}/../assets/signoz/docker-compose.yml")
    },
    {
      for asset_path in fileset("${path.module}/../assets/signoz/config", "*") : "deploy/signoz/config/${asset_path}" => file("${path.module}/../assets/signoz/config/${asset_path}")
    }
  )
  signoz_user_data = templatefile("${path.module}/../templates/signoz-bootstrap.sh.tftpl", {
    assets = local.signoz_assets
  })
}

resource "aws_security_group" "signoz" {
  name   = "${var.name}-signoz"
  vpc_id = var.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "signoz_ui" {
  security_group_id            = aws_security_group.signoz.id
  ip_protocol                  = "tcp"
  from_port                    = 8080
  to_port                      = 8080
  referenced_security_group_id = aws_security_group.load_balancer.id
}

resource "aws_vpc_security_group_ingress_rule" "signoz_otlp" {
  for_each          = toset(["4317", "4318"])
  security_group_id = aws_security_group.signoz.id
  ip_protocol       = "tcp"
  from_port         = tonumber(each.key)
  to_port           = tonumber(each.key)
  cidr_ipv4         = var.application_vpc_cidr
}

resource "aws_vpc_security_group_ingress_rule" "signoz_ssh" {
  for_each          = var.signoz_ssh_allowed_cidrs
  security_group_id = aws_security_group.signoz.id
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = each.value
}

resource "aws_vpc_security_group_egress_rule" "signoz" {
  security_group_id = aws_security_group.signoz.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_iam_role" "signoz" {
  name = "${var.name}-signoz"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "signoz_ssm" {
  role       = aws_iam_role.signoz.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy_attachment" "signoz_cloudwatch_agent" {
  role       = aws_iam_role.signoz.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}

resource "aws_iam_instance_profile" "signoz" {
  name = "${var.name}-signoz"
  role = aws_iam_role.signoz.name
}

resource "aws_instance" "signoz" {
  ami                         = var.signoz_ami_id
  instance_type               = var.signoz_instance_type
  subnet_id                   = var.subnet_id
  associate_public_ip_address = true
  vpc_security_group_ids      = [aws_security_group.signoz.id]
  iam_instance_profile        = aws_iam_instance_profile.signoz.name
  user_data_base64            = base64gzip(local.signoz_user_data)
  user_data_replace_on_change = false
  maintenance_options {
    auto_recovery = "default"
  }
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }
  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.signoz_volume_gib
    encrypted             = true
    delete_on_termination = false
    tags = {
      Name     = "${var.name}-signoz-data"
      Snapshot = local.snapshot_tag
    }
  }
  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = length(base64gzip(local.signoz_user_data)) <= 21844
      error_message = "Compressed SigNoz user data exceeds the EC2 16 KiB limit."
    }
    precondition {
      condition     = startswith(var.signoz_instance_type, "r7g.") || startswith(var.signoz_instance_type, "m7g.") || startswith(var.signoz_instance_type, "c7g.")
      error_message = "The SigNoz AMI is ARM64; choose a supported Graviton instance family."
    }
  }
  depends_on = [aws_iam_role_policy_attachment.signoz_ssm, aws_iam_role_policy_attachment.signoz_cloudwatch_agent]
  tags = {
    Name = "${var.name}-signoz"
  }
}

resource "aws_eip" "signoz" {
  domain = "vpc"
  tags = {
    Name = "${var.name}-signoz"
  }
}

resource "aws_eip_association" "signoz" {
  allocation_id = aws_eip.signoz.id
  instance_id   = aws_instance.signoz.id
}
