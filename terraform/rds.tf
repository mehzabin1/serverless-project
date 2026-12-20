# ------------------------------------------
# LAMBDA SECURITY GROUP
# ------------------------------------------

resource "aws_security_group" "lambda" {
  name        = "${local.name}-lambda-sg"
  description = "Order Lambda Security Group"
  vpc_id      = aws_vpc.main.id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${local.name}-lambda-sg"
  }
}

# ------------------------------------------
# RDS SECURITY GROUP
# ------------------------------------------

resource "aws_security_group" "db" {
  name        = "${local.name}-db-sg"
  description = "Allow MySQL access from Lambda"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "MySQL from Lambda"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.lambda.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${local.name}-db-sg"
  }
}

# ------------------------------------------
# RDS SUBNET GROUP
# ------------------------------------------

resource "aws_db_subnet_group" "main" {
  name       = "${local.name}-db-subnets"
  subnet_ids = aws_subnet.private[*].id

  tags = {
    Name = "${local.name}-db-subnets"
  }
}

# ------------------------------------------
# GENERATE DATABASE PASSWORD
# ------------------------------------------

resource "random_password" "db" {
  length  = 24
  special = false
}

# ------------------------------------------
# RDS MYSQL INSTANCE
# ------------------------------------------

resource "aws_db_instance" "main" {
  identifier = "${local.name}-mysql"

  engine         = "mysql"
  engine_version = "8.0"
  instance_class = var.db_instance_class

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  db_name  = var.db_name
  username = var.db_username
  password = random_password.db.result

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.db.id]

  publicly_accessible = false

  multi_az                = false
  backup_retention_period = 1

  skip_final_snapshot = true
  deletion_protection = false
  apply_immediately   = true

  tags = {
    Name = "${local.name}-mysql"
  }
}

# ------------------------------------------
# AWS SECRETS MANAGER
# ------------------------------------------

resource "aws_secretsmanager_secret" "db" {
  name                    = "${local.name}/rds-mysql-credentials"
  recovery_window_in_days = 0

  tags = {
    Name = "${local.name}-db-secret"
  }
}

resource "aws_secretsmanager_secret_version" "db" {
  secret_id = aws_secretsmanager_secret.db.id

  secret_string = jsonencode({
    username = var.db_username
    password = random_password.db.result
    engine   = "mysql"
    host     = aws_db_instance.main.address
    port     = 3306
    dbname   = var.db_name
  })

  depends_on = [aws_db_instance.main]
}

# ------------------------------------------
# LAMBDA IAM PERMISSION TO READ DB SECRET
# ------------------------------------------

resource "aws_iam_role_policy" "lambda_db_secret" {
  name = "${local.name}-lambda-db-secret"
  # role = aws_iam_role.lambda.id   # [COMMENTED OUT - aws_iam_role.lambda uses for_each, so it needs an instance key]
  role = aws_iam_role.lambda["orders"].id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect = "Allow"

        Action = [
          "secretsmanager:GetSecretValue"
        ]

        Resource = aws_secretsmanager_secret.db.arn
      }
    ]
  })
}

# ------------------------------------------
# [ADDED] SECRETS MANAGER VPC ENDPOINT
# The VPC has no NAT gateway, so the orders Lambda (inside the VPC) can only
# reach Secrets Manager through this interface endpoint (~$7/month).
# ------------------------------------------

resource "aws_security_group" "secrets_endpoint" {
  name        = "${local.name}-secrets-endpoint-sg"
  description = "Secrets Manager VPC endpoint"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "HTTPS from the orders Lambda"
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    security_groups = [aws_security_group.lambda.id]
  }

  tags = {
    Name = "${local.name}-secrets-endpoint-sg"
  }
}

resource "aws_vpc_endpoint" "secretsmanager" {
  vpc_id              = aws_vpc.main.id
  service_name        = "com.amazonaws.${var.aws_region}.secretsmanager"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.private[0].id] # one subnet keeps it to a single endpoint
  security_group_ids  = [aws_security_group.secrets_endpoint.id]
  private_dns_enabled = true

  tags = {
    Name = "${local.name}-secretsmanager-endpoint"
  }
}

# ------------------------------------------
# OUTPUTS
# ------------------------------------------

output "rds_endpoint" {
  value = aws_db_instance.main.address
}

output "rds_port" {
  value = aws_db_instance.main.port
}

output "db_secret_arn" {
  value     = aws_secretsmanager_secret.db.arn
  sensitive = true
}



# resource "aws_security_group" "lambda" {
#   name        = "${local.name}-lambda-sg"
#   description = "Order Lambda"
#   vpc_id      = aws_vpc.main.id

#   egress {
#     from_port   = 0
#     to_port     = 0
#     protocol    = "-1"
#     cidr_blocks = ["0.0.0.0/0"]
#   }
# }

# resource "aws_security_group" "proxy" {
#   name        = "${local.name}-proxy-sg"
#   description = "RDS Proxy"
#   vpc_id      = aws_vpc.main.id

#   ingress {
#     description     = "MySQL from Lambda"
#     from_port       = 3306
#     to_port         = 3306
#     protocol        = "tcp"
#     security_groups = [aws_security_group.lambda.id]
#   }

#   egress {
#     from_port   = 0
#     to_port     = 0
#     protocol    = "-1"
#     cidr_blocks = ["0.0.0.0/0"]
#   }
# }

# resource "aws_security_group" "db" {
#   name        = "${local.name}-db-sg"
#   description = "RDS MySQL"
#   vpc_id      = aws_vpc.main.id

#   ingress {
#     description     = "MySQL from RDS Proxy"
#     from_port       = 3306
#     to_port         = 3306
#     protocol        = "tcp"
#     security_groups = [aws_security_group.proxy.id]
#   }
# }

# resource "aws_db_subnet_group" "main" {
#   name       = "${local.name}-db-subnets"
#   subnet_ids = aws_subnet.private[*].id
# }

# resource "random_password" "db" {
#   length  = 24
#   special = false
# }

# resource "aws_db_instance" "main" {
#   identifier              = "${local.name}-mysql"
#   engine                  = "mysql"
#   engine_version          = "8.0"
#   instance_class          = var.db_instance_class
#   allocated_storage       = 20
#   storage_type            = "gp3"
#   storage_encrypted       = true
#   db_name                 = var.db_name
#   username                = var.db_username
#   password                = random_password.db.result
#   db_subnet_group_name    = aws_db_subnet_group.main.name
#   vpc_security_group_ids  = [aws_security_group.db.id]
#   publicly_accessible     = false
#   multi_az                = false # set true for production
#   backup_retention_period = 1
#   skip_final_snapshot     = true
#   deletion_protection     = false
#   apply_immediately       = true
# }

# # Credentials used by RDS Proxy to talk to MySQL (Lambda itself uses IAM auth, no password)
# resource "aws_secretsmanager_secret" "db" {
#   name                    = "${local.name}/rds-mysql-credentials"
#   recovery_window_in_days = 0
# }

# resource "aws_secretsmanager_secret_version" "db" {
#   secret_id = aws_secretsmanager_secret.db.id
#   secret_string = jsonencode({
#     username = var.db_username
#     password = random_password.db.result
#   })
# }

# data "aws_iam_policy_document" "proxy_assume" {
#   statement {
#     actions = ["sts:AssumeRole"]
#     principals {
#       type        = "Service"
#       identifiers = ["rds.amazonaws.com"]
#     }
#   }
# }

# resource "aws_iam_role" "proxy" {
#   name               = "${local.name}-rds-proxy-role"
#   assume_role_policy = data.aws_iam_policy_document.proxy_assume.json
# }

# resource "aws_iam_role_policy" "proxy" {
#   role = aws_iam_role.proxy.id
#   policy = jsonencode({
#     Version = "2012-10-17"
#     Statement = [{
#       Effect   = "Allow"
#       Action   = ["secretsmanager:GetSecretValue"]
#       Resource = aws_secretsmanager_secret.db.arn
#     }]
#   })
# }

# resource "aws_db_proxy" "main" {
#   name                   = "${local.name}-proxy"
#   engine_family          = "MYSQL"
#   role_arn               = aws_iam_role.proxy.arn
#   vpc_subnet_ids         = aws_subnet.private[*].id
#   vpc_security_group_ids = [aws_security_group.proxy.id]
#   require_tls            = true
#   idle_client_timeout    = 1800

#   auth {
#     auth_scheme = "SECRETS"
#     iam_auth    = "REQUIRED"
#     secret_arn  = aws_secretsmanager_secret.db.arn
#   }

#   depends_on = [aws_secretsmanager_secret_version.db, aws_iam_role_policy.proxy]
# }

# resource "aws_db_proxy_default_target_group" "main" {
#   db_proxy_name = aws_db_proxy.main.name

#   connection_pool_config {
#     max_connections_percent = 90
#   }
# }

# resource "aws_db_proxy_target" "main" {
#   db_proxy_name          = aws_db_proxy.main.name
#   target_group_name      = aws_db_proxy_default_target_group.main.name
#   db_instance_identifier = aws_db_instance.main.identifier
# }