output "app_url" {
  description = "Base URL of the API"
  value       = var.certificate_arn == "" ? "http://${module.alb.dns_name}" : "https://${module.alb.dns_name}"
}

output "alb_dns_name" {
  description = "DNS name of the load balancer"
  value       = module.alb.dns_name
}

output "cluster_name" {
  description = "ECS cluster name"
  value       = module.service.cluster_name
}

output "service_name" {
  description = "ECS service name"
  value       = module.service.service_name
}

output "log_group_name" {
  description = "CloudWatch log group with the app logs"
  value       = module.service.log_group_name
}
