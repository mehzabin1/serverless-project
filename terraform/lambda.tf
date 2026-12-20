data "archive_file" "catalog" {
  type        = "zip"
  source_dir  = "${path.module}/../app/catalog"
  output_path = "${path.module}/.build/catalog.zip"
}

data "archive_file" "cart" {
  type        = "zip"
  source_dir  = "${path.module}/../app/cart"
  output_path = "${path.module}/.build/cart.zip"
}

# Produced by scripts/build.sh (handler + pymysql)
data "archive_file" "orders" {
  type        = "zip"
  source_dir  = "${path.module}/../build/orders"
  output_path = "${path.module}/.build/orders.zip"
}

data "archive_file" "notifier" {
  type        = "zip"
  source_dir  = "${path.module}/../app/notifier"
  output_path = "${path.module}/.build/notifier.zip"
}

data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda" {
  for_each           = local.functions
  name               = "${local.name}-${each.key}-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

resource "aws_iam_role_policy_attachment" "basic" {
  for_each   = local.functions
  role       = aws_iam_role.lambda[each.key].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy_attachment" "orders_vpc" {
  role       = aws_iam_role.lambda["orders"].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

resource "aws_iam_role_policy" "catalog" {
  role = aws_iam_role.lambda["catalog"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["dynamodb:GetItem", "dynamodb:Query", "dynamodb:Scan"]
      Resource = [aws_dynamodb_table.products.arn, "${aws_dynamodb_table.products.arn}/index/*"]
    }]
  })
}

resource "aws_iam_role_policy" "cart" {
  role = aws_iam_role.lambda["cart"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:DeleteItem"]
        Resource = aws_dynamodb_table.cart.arn
      },
      {
        Effect   = "Allow"
        Action   = ["events:PutEvents"]
        Resource = aws_cloudwatch_event_bus.shop.arn
      }
    ]
  })
}

resource "aws_iam_role_policy" "orders" {
  role = aws_iam_role.lambda["orders"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # [COMMENTED OUT - RDS Proxy removed] IAM database auth through the proxy is no longer used.
      # The Lambda now reads the DB password from Secrets Manager (policy: aws_iam_role_policy.lambda_db_secret in rds.tf).
      # {
      #   Effect = "Allow"
      #   Action = ["rds-db:connect"]
      #   # proxy resource id = last segment of the proxy ARN (prx-xxxx)
      #   Resource = "arn:aws:rds-db:${var.aws_region}:${data.aws_caller_identity.current.account_id}:dbuser:${element(split(":", aws_db_proxy.main.arn), 6)}/${var.db_username}"
      # },
      {
        Effect   = "Allow"
        Action   = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
        Resource = aws_sqs_queue.orders.arn
      }
    ]
  })
}

resource "aws_cloudwatch_log_group" "lambda" {
  for_each          = local.functions
  name              = "/aws/lambda/${local.name}-${each.key}"
  retention_in_days = 14
}

resource "aws_lambda_function" "catalog" {
  function_name    = "${local.name}-catalog"
  role             = aws_iam_role.lambda["catalog"].arn
  runtime          = "python3.12"
  architectures    = ["arm64"]
  handler          = "handler.handler"
  filename         = data.archive_file.catalog.output_path
  source_code_hash = data.archive_file.catalog.output_base64sha256
  memory_size      = 256
  timeout          = 10

  environment {
    variables = { PRODUCTS_TABLE = aws_dynamodb_table.products.name }
  }

  depends_on = [aws_cloudwatch_log_group.lambda, aws_iam_role_policy_attachment.basic]
}

resource "aws_lambda_function" "cart" {
  function_name    = "${local.name}-cart"
  role             = aws_iam_role.lambda["cart"].arn
  runtime          = "python3.12"
  architectures    = ["arm64"]
  handler          = "handler.handler"
  filename         = data.archive_file.cart.output_path
  source_code_hash = data.archive_file.cart.output_base64sha256
  memory_size      = 256
  timeout          = 10

  environment {
    variables = {
      CART_TABLE     = aws_dynamodb_table.cart.name
      EVENT_BUS_NAME = aws_cloudwatch_event_bus.shop.name
    }
  }

  depends_on = [aws_cloudwatch_log_group.lambda, aws_iam_role_policy_attachment.basic]
}

resource "aws_lambda_function" "orders" {
  function_name    = "${local.name}-orders"
  role             = aws_iam_role.lambda["orders"].arn
  runtime          = "python3.12"
  architectures    = ["arm64"]
  handler          = "handler.handler"
  filename         = data.archive_file.orders.output_path
  source_code_hash = data.archive_file.orders.output_base64sha256
  memory_size      = 512
  timeout          = 30

  # vpc_config {
  #   subnet_ids         = aws_subnet.private[*].id
  #   security_group_ids = [aws_security_group.lambda.id]
  # }

  # environment {
  #   variables = {
  #     DB_HOST = aws_db_proxy.main.endpoint
  #     DB_NAME = var.db_name
  #     DB_USER = var.db_username
  #   }
  # }


  environment {
    variables = {
      DB_SECRET_ARN = aws_secretsmanager_secret.db.arn
      DB_HOST       = aws_db_instance.main.address
      DB_PORT       = "3306"
      DB_NAME       = var.db_name
    }
  }

  vpc_config {
    subnet_ids = aws_subnet.private[*].id

    security_group_ids = [
      aws_security_group.lambda.id
    ]
  }

  depends_on = [
    aws_cloudwatch_log_group.lambda,
    aws_iam_role_policy_attachment.orders_vpc,
    # aws_db_proxy_target.main,   # [COMMENTED OUT - RDS Proxy removed]
    # [ADDED] make sure the DB, its secret and the Secrets Manager endpoint exist before the Lambda
    aws_db_instance.main,
    aws_secretsmanager_secret_version.db,
    aws_iam_role_policy.lambda_db_secret,
    aws_vpc_endpoint.secretsmanager,
  ]
}

resource "aws_lambda_event_source_mapping" "orders_sqs" {
  event_source_arn = aws_sqs_queue.orders.arn
  function_name    = aws_lambda_function.orders.arn
  batch_size       = 5
}

resource "aws_iam_role_policy" "notifier" {
  role = aws_iam_role.lambda["notifier"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["ssm:GetParameter"]
      Resource = aws_ssm_parameter.smtp_password.arn
    }]
  })
}

resource "aws_lambda_function" "notifier" {
  function_name    = "${local.name}-notifier"
  role             = aws_iam_role.lambda["notifier"].arn
  runtime          = "python3.12"
  architectures    = ["arm64"]
  handler          = "handler.handler"
  filename         = data.archive_file.notifier.output_path
  source_code_hash = data.archive_file.notifier.output_base64sha256
  memory_size      = 128
  timeout          = 15

  environment {
    variables = {
      SMTP_HOST           = var.smtp_host
      SMTP_PORT           = tostring(var.smtp_port)
      SMTP_USERNAME       = var.smtp_username
      FROM_EMAIL          = var.smtp_from_email
      SMTP_PASSWORD_PARAM = aws_ssm_parameter.smtp_password.name
    }
  }

  depends_on = [aws_cloudwatch_log_group.lambda, aws_iam_role_policy_attachment.basic]
}