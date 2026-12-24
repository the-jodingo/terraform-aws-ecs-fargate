variable "name" {
  description = "Name prefix for every resource"
  type        = string
}

variable "vpc_id" {
  description = "VPC for the target group"
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnets for the load balancer (one per AZ)"
  type        = list(string)
}

variable "alb_security_group_id" {
  description = "Security group for the load balancer"
  type        = string
}

variable "access_logs_bucket" {
  description = "S3 bucket for access logs"
  type        = string
}

variable "certificate_arn" {
  description = "ACM certificate ARN; empty means HTTP only"
  type        = string
  default     = ""
}

variable "deletion_protection" {
  description = "Protect the load balancer from deletion"
  type        = bool
  default     = false
}

variable "container_port" {
  description = "Port the container listens on"
  type        = number
}
