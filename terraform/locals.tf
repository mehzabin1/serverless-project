data "aws_caller_identity" "current" {}
data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  name      = "${var.project_name}-${var.environment}"
  azs       = slice(data.aws_availability_zones.available.names, 0, 2)
  api_functions = toset(["catalog", "cart", "orders", "payments"])
  functions     = toset(["catalog", "cart", "orders", "notifier", "payments"])
}

# before adding payment

# api_functions = toset(["catalog", "cart", "orders"])
# functions     = toset(["catalog", "cart", "orders", "notifier"])