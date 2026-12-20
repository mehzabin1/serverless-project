variable "aws_region" {
  type    = string
  default = "us-east-1"

  validation {
    condition     = var.aws_region == "us-east-1"
    error_message = "This project is locked to us-east-1 (WAF for CloudFront must live there)."
  }
}

variable "project_name" {
  type    = string
  default = "shopnova"
}

variable "environment" {
  type    = string
  default = "dev"
}

# variable "db_instance_class" {
#   type    = string
#   default = "db.t4g.micro"
# }

# variable "db_name" {
#   type    = string
#   default = "shop"
# }

# variable "db_username" {
#   type    = string
#   default = "admin"
# }

variable "smtp_host" {
  type        = string
  description = "SMTP server hostname, e.g. smtp.gmail.com or email-smtp.us-east-1.amazonaws.com"
}

variable "smtp_port" {
  type        = number
  default     = 587
  description = "587 (STARTTLS) or 465 (implicit TLS). Port 25 is throttled by AWS Lambda."
}

variable "smtp_username" {
  type        = string
  description = "SMTP login user"
}

variable "smtp_password" {
  type        = string
  sensitive   = true
  description = "SMTP password / app password / SES SMTP password"
}

variable "smtp_from_email" {
  type        = string
  description = "From address for order confirmation emails (must be allowed by your SMTP provider)"
}

variable "alarm_email" {
  type        = string
  description = "Email that receives CloudWatch alarm notifications"
}
#---------------------------database--------------------#


variable "db_name" {
  description = "NOVA MART database name"
  type        = string
  default     = "novamart"
}

variable "db_username" {
  description = "MySQL database username"
  type        = string
  default     = "admin"
}

variable "db_instance_class" {
  description = "RDS instance class"
  type        = string
  default     = "db.t3.micro"
}


# payment

variable "razorpay_key_id" {
  type        = string
  description = "Razorpay key id (rzp_test_...)"
}

variable "razorpay_key_secret" {
  type      = string
  sensitive = true
}

variable "razorpay_webhook_secret" {
  type        = string
  sensitive   = true
  description = "Any random string; must match the secret set in the Razorpay dashboard"
}

variable "payment_currency" {
  type    = string
  default = "INR"
}