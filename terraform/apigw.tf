locals {
  lambda_arns = {
    catalog = aws_lambda_function.catalog.arn
    cart    = aws_lambda_function.cart.arn
    orders  = aws_lambda_function.orders.arn
    payments = aws_lambda_function.payments.arn
  }

  # auth = true -> requires a valid Cognito ID token
  routes = {
    "GET /api/products"          = { fn = "catalog", auth = false }
    "GET /api/products/{id}"     = { fn = "catalog", auth = false }
    "GET /api/cart"              = { fn = "cart", auth = true }
    "PUT /api/cart"              = { fn = "cart", auth = true }
    "POST /api/cart/checkout"    = { fn = "cart", auth = true }
    "GET /api/orders"            = { fn = "orders", auth = true }
    "POST /api/payments/create-order" = { fn = "payments", auth = true }
    "POST /api/payments/verify"       = { fn = "payments", auth = true }
    "POST /api/payments/webhook"      = { fn = "payments", auth = false }
  }
}

resource "aws_apigatewayv2_api" "main" {
  name          = "${local.name}-api"
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_authorizer" "cognito" {
  api_id           = aws_apigatewayv2_api.main.id
  name             = "cognito-jwt"
  authorizer_type  = "JWT"
  identity_sources = ["$request.header.Authorization"]

  jwt_configuration {
    audience = [aws_cognito_user_pool_client.web.id]
    issuer   = "https://${aws_cognito_user_pool.main.endpoint}"
  }
}

resource "aws_apigatewayv2_integration" "fn" {
  for_each               = local.api_functions
  api_id                 = aws_apigatewayv2_api.main.id
  integration_type       = "AWS_PROXY"
  integration_uri        = local.lambda_arns[each.key]
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "r" {
  for_each           = local.routes
  api_id             = aws_apigatewayv2_api.main.id
  route_key          = each.key
  target             = "integrations/${aws_apigatewayv2_integration.fn[each.value.fn].id}"
  authorization_type = each.value.auth ? "JWT" : "NONE"
  authorizer_id      = each.value.auth ? aws_apigatewayv2_authorizer.cognito.id : null
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.main.id
  name        = "$default"
  auto_deploy = true

  default_route_settings {
    throttling_burst_limit = 100
    throttling_rate_limit  = 50
  }

}

resource "aws_lambda_permission" "apigw" {
  for_each      = local.api_functions
  statement_id  = "AllowAPIGateway"
  action        = "lambda:InvokeFunction"
  function_name = "${local.name}-${each.key}"
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.main.execution_arn}/*/*"

  depends_on = [aws_lambda_function.catalog, aws_lambda_function.cart, aws_lambda_function.orders]
}
