resource "aws_iam_role" "snapshots" {
  name = "${var.name}-signoz-snapshots"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "dlm.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "snapshots" {
  role       = aws_iam_role.snapshots.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSDataLifecycleManagerServiceRole"
}

resource "aws_dlm_lifecycle_policy" "signoz" {
  description        = "${var.name} SigNoz daily snapshots"
  execution_role_arn = aws_iam_role.snapshots.arn
  state              = "ENABLED"
  policy_details {
    resource_types = ["VOLUME"]
    target_tags = {
      Snapshot = local.snapshot_tag
    }
    schedule {
      name      = "daily"
      copy_tags = true
      create_rule {
        interval      = 24
        interval_unit = "HOURS"
        times         = ["03:00"]
      }
      retain_rule {
        interval      = var.snapshot_retention_days
        interval_unit = "DAYS"
      }
      tags_to_add = {
        SnapshotPolicy = "${var.name}-signoz-daily"
      }
    }
  }
  depends_on = [aws_iam_role_policy_attachment.snapshots]
}
