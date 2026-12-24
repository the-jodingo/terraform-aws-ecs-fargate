# --- General -------------------------------------------------------------------

variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Short name used in every resource name"
  type        = string
  default     = "rag-api"
}

variable "environment" {
  description = "Environment name, for example dev or prod"
  type        = string
  default     = "dev"
}

variable "tags" {
  description = "Extra tags added to every resource"
  type        = map(string)
  default     = {}
}

variable "log_retention_days" {
  description = "Days to keep the app logs and VPC flow logs"
  type        = number
  default     = 365
}

# --- Network -------------------------------------------------------------------

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.30.0.0/16"
}

variable "az_count" {
  description = "Number of Availability Zones to use (2 or 3)"
  type        = number
  default     = 2

  validation {
    condition     = var.az_count >= 2 && var.az_count <= 3
    error_message = "az_count must be 2 or 3."
  }
}

variable "single_nat_gateway" {
  description = "Use one NAT gateway for all AZs (cheaper) instead of one per AZ (more resilient)"
  type        = bool
  default     = true
}

variable "allowed_cidrs" {
  description = "IPv4 CIDR ranges that may call the API. Every question costs OpenAI credit, so there is no open default."
  type        = set(string)

  validation {
    condition     = length(var.allowed_cidrs) > 0 && alltrue([for c in var.allowed_cidrs : can(cidrnetmask(c))])
    error_message = "allowed_cidrs needs at least one valid IPv4 CIDR, for example 203.0.113.7/32."
  }
}

# --- Load balancer -------------------------------------------------------------

variable "certificate_arn" {
  description = "ACM certificate ARN for HTTPS. Leave empty to serve HTTP only."
  type        = string
  default     = ""
}

variable "alb_deletion_protection" {
  description = "Protect the load balancer from deletion (turn on for production)"
  type        = bool
  default     = false
}

variable "logs_force_destroy" {
  description = "Let terraform destroy delete the log bucket even when it holds logs (lab only)"
  type        = bool
  default     = true
}

# --- Service -------------------------------------------------------------------

variable "image_uri" {
  description = "Image to run, for example <account>.dkr.ecr.us-east-1.amazonaws.com/rag-api:1a2b3c4"
  type        = string
}

variable "openai_secret_arn" {
  description = "Secret that holds the OpenAI API key (output of bootstrap/)"
  type        = string
}

variable "container_port" {
  description = "Port the container listens on"
  type        = number
  default     = 8000
}

variable "task_cpu" {
  description = "Task CPU units (1024 = 1 vCPU)"
  type        = number
  default     = 1024
}

variable "task_memory" {
  description = "Task memory in MiB; the reranker model needs about 2 GiB"
  type        = number
  default     = 4096
}

variable "cpu_architecture" {
  description = "ARM64 or X86_64; must match the image you pushed"
  type        = string
  default     = "ARM64"

  validation {
    condition     = contains(["ARM64", "X86_64"], var.cpu_architecture)
    error_message = "cpu_architecture must be ARM64 or X86_64."
  }
}

variable "min_tasks" {
  description = "Fewest tasks to run"
  type        = number
  default     = 2
}

variable "max_tasks" {
  description = "Most tasks to run"
  type        = number
  default     = 4
}

variable "cpu_target_percent" {
  description = "Average CPU that auto scaling keeps the tasks at"
  type        = number
  default     = 60
}

variable "requests_per_task" {
  description = "Requests per task per minute before auto scaling adds a task"
  type        = number
  default     = 60
}
