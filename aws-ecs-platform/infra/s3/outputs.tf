output "buckets" {
  value = {
    for name, bucket in aws_s3_bucket.buckets : name => {
      id                          = bucket.id
      arn                         = bucket.arn
      bucket_regional_domain_name = bucket.bucket_regional_domain_name
    }
  }
}

output "alb_logs_bucket" {
  value = aws_s3_bucket_policy.alb_logs.bucket
}
