resource "aws_s3_bucket" "buckets" {
  for_each      = toset(["documents"])
  bucket_prefix = "${substr(var.name, 0, 20)}-${each.key}-"
  force_destroy = false
}

resource "aws_s3_bucket_public_access_block" "block_public_access" {
  for_each                = aws_s3_bucket.buckets
  bucket                  = each.value.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "bucket_encryption" {
  for_each = aws_s3_bucket.buckets
  bucket   = each.value.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "bucket_versioning" {
  for_each = aws_s3_bucket.buckets
  bucket   = each.value.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_policy" "documents" {
  bucket = aws_s3_bucket.buckets["documents"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource  = [aws_s3_bucket.buckets["documents"].arn, "${aws_s3_bucket.buckets["documents"].arn}/*"]
      Condition = {
        Bool = {
          "aws:SecureTransport" = "false"
        }
      }
    }]
  })
}

resource "aws_s3_bucket_cors_configuration" "documents" {
  bucket = aws_s3_bucket.buckets["documents"].id
  cors_rule {
    allowed_origins = ["https://${var.application_domain}"]
    allowed_methods = ["GET", "HEAD", "PUT", "POST"]
    allowed_headers = ["*"]
    expose_headers  = ["ETag"]
    max_age_seconds = 3600
  }
}

resource "aws_s3_bucket_metric" "documents" {
  bucket = aws_s3_bucket.buckets["documents"].id
  name   = "EntireBucket"
}
