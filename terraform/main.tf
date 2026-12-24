locals {
  name = "${var.project_name}-${var.environment}"

  common_tags = merge(var.tags, {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "terraform"
    Repository  = "github.com/the-jodingo/terraform-aws-ecs-fargate"
  })
}

data "aws_caller_identity" "current" {}

module "network" {
  source = "./modules/network"

  name                    = local.name
  vpc_cidr                = var.vpc_cidr
  az_count                = var.az_count
  single_nat_gateway      = var.single_nat_gateway
  flow_log_retention_days = var.log_retention_days
}

module "security" {
  source = "./modules/security"

  name           = local.name
  vpc_id         = module.network.vpc_id
  container_port = var.container_port
  allowed_cidrs  = var.allowed_cidrs
}

module "alb" {
  source = "./modules/alb"

  name                  = local.name
  vpc_id                = module.network.vpc_id
  public_subnet_ids     = module.network.public_subnet_ids
  alb_security_group_id = module.security.alb_security_group_id
  container_port        = var.container_port
  certificate_arn       = var.certificate_arn
  deletion_protection   = var.alb_deletion_protection

  # Referencing the bucket policy (not the bucket) makes the ALB wait until
  # the policy that lets it write logs exists.
  access_logs_bucket = aws_s3_bucket_policy.logs.bucket
}

module "service" {
  source = "./modules/service"

  name                = local.name
  image_uri           = var.image_uri
  container_port      = var.container_port
  cpu                 = var.task_cpu
  memory              = var.task_memory
  cpu_architecture    = var.cpu_architecture
  openai_secret_arn   = var.openai_secret_arn
  subnet_ids          = module.network.app_subnet_ids
  security_group_id   = module.security.app_security_group_id
  target_group_arn    = module.alb.target_group_arn
  listener_arn        = module.alb.http_listener_arn
  request_count_label = module.alb.request_count_label
  min_tasks           = var.min_tasks
  max_tasks           = var.max_tasks
  cpu_target_percent  = var.cpu_target_percent
  requests_per_task   = var.requests_per_task
  log_retention_days  = var.log_retention_days
}
