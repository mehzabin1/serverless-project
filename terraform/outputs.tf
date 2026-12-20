output "site_url" {
  value = "https://${aws_cloudfront_distribution.main.domain_name}"
}

output "cloudfront_distribution_id" {
  value = aws_cloudfront_distribution.main.id
}

output "frontend_bucket" {
  value = aws_s3_bucket.frontend.bucket
}

output "products_table" {
  value = aws_dynamodb_table.products.name
}

output "api_endpoint" {
  value = aws_apigatewayv2_api.main.api_endpoint
}

# [COMMENTED OUT - RDS Proxy removed] replaced by output "rds_endpoint" in rds.tf
# output "rds_proxy_endpoint" {
#   value = aws_db_proxy.main.endpoint
# }

output "user_pool_id" {
  value = aws_cognito_user_pool.main.id
}

output "user_pool_client_id" {
  value = aws_cognito_user_pool_client.web.id
}

output "alerts_topic_arn" {
  value = aws_sns_topic.alerts.arn
}