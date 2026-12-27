resource "aws_acm_certificate" "shared" {
  domain_name               = var.application_domain
  subject_alternative_names = ["*.${var.application_domain}"]
  validation_method         = "DNS"
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_route53_record" "validation" {
  zone_id         = var.hosted_zone_id
  name            = one([for option in aws_acm_certificate.shared.domain_validation_options : option.resource_record_name if option.domain_name == var.application_domain])
  type            = one([for option in aws_acm_certificate.shared.domain_validation_options : option.resource_record_type if option.domain_name == var.application_domain])
  records         = [one([for option in aws_acm_certificate.shared.domain_validation_options : option.resource_record_value if option.domain_name == var.application_domain])]
  ttl             = 60
  allow_overwrite = true
}

resource "aws_acm_certificate_validation" "shared" {
  certificate_arn         = aws_acm_certificate.shared.arn
  validation_record_fqdns = [aws_route53_record.validation.fqdn]
}
