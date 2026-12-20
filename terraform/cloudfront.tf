# Managed policies looked up by name (IDs differ/can change, names do not)
data "aws_cloudfront_cache_policy" "optimized" {
  name = "Managed-CachingOptimized"
}

data "aws_cloudfront_cache_policy" "disabled" {
  name = "Managed-CachingDisabled"
}

data "aws_cloudfront_origin_request_policy" "all_viewer_except_host" {
  name = "Managed-AllViewerExceptHostHeader"
}

resource "aws_cloudfront_origin_access_control" "s3" {
  name                              = "${local.name}-s3-oac"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_distribution" "main" {
  enabled             = true
  is_ipv6_enabled     = true
  comment             = "${local.name} storefront"
  default_root_object = "index.html"
  price_class         = "PriceClass_100"
  web_acl_id          = aws_wafv2_web_acl.main.arn

  # Origin 1: static frontend (S3 via OAC)
  origin {
    origin_id                = "s3-frontend"
    domain_name              = aws_s3_bucket.frontend.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.s3.id
  }

  # Origin 2: API Gateway
  origin {
    origin_id   = "api"
    domain_name = replace(aws_apigatewayv2_api.main.api_endpoint, "https://", "")

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "https-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  default_cache_behavior {
    target_origin_id       = "s3-frontend"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true
    cache_policy_id        = data.aws_cloudfront_cache_policy.optimized.id
  }

  ordered_cache_behavior {
    path_pattern             = "/api/*"
    target_origin_id         = "api"
    viewer_protocol_policy   = "redirect-to-https"
    allowed_methods          = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods           = ["GET", "HEAD"]
    cache_policy_id          = data.aws_cloudfront_cache_policy.disabled.id
    origin_request_policy_id = data.aws_cloudfront_origin_request_policy.all_viewer_except_host.id
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  # [ADDED] custom domain names (certificate is created in domain.tf)
  aliases = [var.domain_name, "www.${var.domain_name}"]

  # [COMMENTED OUT - replaced by the ACM certificate below]
  # viewer_certificate {
  #   cloudfront_default_certificate = true
  # }

  viewer_certificate {
    acm_certificate_arn      = aws_acm_certificate_validation.site.certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }
}

# # Managed policies looked up by name (IDs differ/can change, names do not)


# data "aws_cloudfront_cache_policy" "optimized" {
#   name = "Managed-CachingOptimized"
# }

# data "aws_cloudfront_cache_policy" "disabled" {
#   name = "Managed-CachingDisabled"
# }

# data "aws_cloudfront_origin_request_policy" "all_viewer_except_host" {
#   name = "Managed-AllViewerExceptHostHeader"
# }

# resource "aws_cloudfront_origin_access_control" "s3" {
#   name                              = "${local.name}-s3-oac"
#   origin_access_control_origin_type = "s3"
#   signing_behavior                  = "always"
#   signing_protocol                  = "sigv4"
# }

# resource "aws_cloudfront_distribution" "main" {
#   enabled             = true
#   is_ipv6_enabled     = true
#   comment             = "${local.name} storefront"
#   default_root_object = "index.html"
#   price_class         = "PriceClass_100"
#   web_acl_id          = aws_wafv2_web_acl.main.arn

#   # Origin 1: static frontend (S3 via OAC)
#   origin {
#     origin_id                = "s3-frontend"
#     domain_name              = aws_s3_bucket.frontend.bucket_regional_domain_name
#     origin_access_control_id = aws_cloudfront_origin_access_control.s3.id
#   }

#   # Origin 2: API Gateway
#   origin {
#     origin_id   = "api"
#     domain_name = replace(aws_apigatewayv2_api.main.api_endpoint, "https://", "")

#     custom_origin_config {
#       http_port              = 80
#       https_port             = 443
#       origin_protocol_policy = "https-only"
#       origin_ssl_protocols   = ["TLSv1.2"]
#     }
#   }

#   default_cache_behavior {
#     target_origin_id       = "s3-frontend"
#     viewer_protocol_policy = "redirect-to-https"
#     allowed_methods        = ["GET", "HEAD"]
#     cached_methods         = ["GET", "HEAD"]
#     compress               = true
#     cache_policy_id        = data.aws_cloudfront_cache_policy.optimized.id
#   }

#   ordered_cache_behavior {
#     path_pattern             = "/api/*"
#     target_origin_id         = "api"
#     viewer_protocol_policy   = "redirect-to-https"
#     allowed_methods          = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
#     cached_methods           = ["GET", "HEAD"]
#     cache_policy_id          = data.aws_cloudfront_cache_policy.disabled.id
#     origin_request_policy_id = data.aws_cloudfront_origin_request_policy.all_viewer_except_host.id
#   }

#   restrictions {
#     geo_restriction {
#       restriction_type = "none"
#     }
#   }

#   viewer_certificate {
#     cloudfront_default_certificate = true
#   }
# }
