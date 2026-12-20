# [ADDED] Custom domain + ACM certificate for CloudFront.
# CloudFront certificates must be in us-east-1, which is already this project's region.

variable "domain_name" {
  type        = string
  default     = "mehz.in"
  description = "Root domain, served together with www.<domain>. Needs an existing Route 53 public hosted zone."
}

# Looks up the hosted zone you already have in Route 53 (does not create one).
data "aws_route53_zone" "main" {
  name         = var.domain_name
  private_zone = false
}

resource "aws_acm_certificate" "site" {
  domain_name               = var.domain_name
  subject_alternative_names = ["www.${var.domain_name}"]
  validation_method         = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

# DNS records that prove you own the domain
resource "aws_route53_record" "cert_validation" {
  for_each = {
    for dvo in aws_acm_certificate.site.domain_validation_options : dvo.domain_name => {
      name   = dvo.resource_record_name
      record = dvo.resource_record_value
      type   = dvo.resource_record_type
    }
  }

  zone_id         = data.aws_route53_zone.main.zone_id
  name            = each.value.name
  type            = each.value.type
  records         = [each.value.record]
  ttl             = 60
  allow_overwrite = true
}

# Waits until the certificate is issued
resource "aws_acm_certificate_validation" "site" {
  certificate_arn         = aws_acm_certificate.site.arn
  validation_record_fqdns = [for r in aws_route53_record.cert_validation : r.fqdn]
}

# mehz.in and www.mehz.in -> CloudFront (IPv4 + IPv6)
resource "aws_route53_record" "site" {
  for_each = {
    for p in setproduct([var.domain_name, "www.${var.domain_name}"], ["A", "AAAA"]) :
    "${p[0]}-${p[1]}" => { name = p[0], type = p[1] }
  }

  zone_id = data.aws_route53_zone.main.zone_id
  name    = each.value.name
  type    = each.value.type

  alias {
    name                   = aws_cloudfront_distribution.main.domain_name
    zone_id                = aws_cloudfront_distribution.main.hosted_zone_id
    evaluate_target_health = false
  }
}

# (named custom_domain_url because outputs.tf already has site_url)
output "custom_domain_url" {
  value = "https://${var.domain_name}"
}