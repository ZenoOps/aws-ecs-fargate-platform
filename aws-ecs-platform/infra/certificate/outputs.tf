output "certificate_arn" {
  description = "Validated ARN; usable on a listener only after DNS validation completes."
  value       = aws_acm_certificate_validation.shared.certificate_arn
}

output "domains" {
  value = concat([aws_acm_certificate.shared.domain_name], tolist(aws_acm_certificate.shared.subject_alternative_names))
}
