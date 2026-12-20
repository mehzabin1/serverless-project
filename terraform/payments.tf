# ---------------------------------------------------------------------------
# Payment gateway (Razorpay, test mode). Drop this file next to lambda.tf.
# The Lambda is intentionally NOT in the VPC: the VPC has no NAT/IGW, and the
# function must reach api.razorpay.com (same reason `cart` is outside the VPC).
# ---------------------------------------------------------------------------

data "archive_file" "payments" {
  type        = "zip"
  source_dir  = "${path.module}/../app/payments"
  output_path = "${path.module}/.build/payments.zip"
}

# Secrets live in SSM (SecureString), same pattern as smtp.tf.
# Note: values also end up in the Terraform state - keep the state bucket private.
resource "aws_ssm_parameter" "razorpay_key_secret" {
  name  = "/${local.name}/razorpay/key_secret"
  type  = "SecureString"
  value = var.razorpay_key_secret
}

resource "aws_ssm_parameter" "razorpay_webhook_secret" {
  name  = "/${local.name}/razorpay/webhook_secret"
  type  = "SecureString"
  value = var.razorpay_webhook_secret
}

resource "aws_iam_role_policy" "payments" {
  role = aws_iam_role.lambda["payments"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = ["ssm:GetParameter"]
        Resource = [
          aws_ssm_parameter.razorpay_key_secret.arn,
          aws_ssm_parameter.razorpay_webhook_secret.arn,
        ]
      },
      {
        Effect   = "Allow"
        Action   = ["dynamodb:GetItem"]
        Resource = [aws_dynamodb_table.cart.arn, aws_dynamodb_table.products.arn]
      },
      {
        Effect   = "Allow"
        Action   = ["events:PutEvents"]
        Resource = aws_cloudwatch_event_bus.shop.arn
      }
    ]
  })
}

resource "aws_lambda_function" "payments" {
  function_name    = "${local.name}-payments"
  role             = aws_iam_role.lambda["payments"].arn
  runtime          = "python3.12"
  architectures    = ["arm64"]
  handler          = "handler.handler"
  filename         = data.archive_file.payments.output_path
  source_code_hash = data.archive_file.payments.output_base64sha256
  memory_size      = 256
  timeout          = 15

  environment {
    variables = {
      CART_TABLE                    = aws_dynamodb_table.cart.name
      PRODUCTS_TABLE                = aws_dynamodb_table.products.name
      EVENT_BUS_NAME                = aws_cloudwatch_event_bus.shop.name
      RAZORPAY_KEY_ID               = var.razorpay_key_id
      RAZORPAY_KEY_SECRET_PARAM     = aws_ssm_parameter.razorpay_key_secret.name
      RAZORPAY_WEBHOOK_SECRET_PARAM = aws_ssm_parameter.razorpay_webhook_secret.name
      CURRENCY                      = var.payment_currency
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.lambda,
    aws_iam_role_policy_attachment.basic,
    aws_iam_role_policy.payments,
  ]
}

# Paste this URL into Razorpay Dashboard > Settings > Webhooks (event: order.paid)
output "razorpay_webhook_url" {
  value = "https://${aws_cloudfront_distribution.main.domain_name}/api/payments/webhook"
}

# ---------------------------------------------------------------------------
# OPTIONAL: feed paid orders into the existing orders queue.
# Only enable once the orders Lambda can handle a "PaymentSucceeded" detail-type,
# and add this rule's ARN to the Condition in aws_sqs_queue_policy.orders
# (messaging.tf), e.g. "aws:SourceArn" = [checkout.arn, payment_succeeded.arn].
# ---------------------------------------------------------------------------
resource "aws_cloudwatch_event_rule" "payment_succeeded" {
  name           = "${local.name}-payment-succeeded"
  event_bus_name = aws_cloudwatch_event_bus.shop.name
  event_pattern = jsonencode({
    source        = ["shop.payments"]
    "detail-type" = ["PaymentSucceeded"]
  })
}

resource "aws_cloudwatch_event_target" "payment_succeeded_sqs" {
  rule           = aws_cloudwatch_event_rule.payment_succeeded.name
  event_bus_name = aws_cloudwatch_event_bus.shop.name
  target_id      = "orders-queue"
  arn            = aws_sqs_queue.orders.arn
}