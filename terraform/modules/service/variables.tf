variable "name" {
  description = "Name of the cluster and service, and prefix for the roles"
  type        = string
}

variable "image_uri" {
  description = "Container image to run, with its tag"
  type        = string
}

variable "container_port" {
  description = "Port the container listens on"
  type        = number
}

variable "cpu" {
  description = "Task CPU units (1024 = 1 vCPU)"
  type        = number
}

variable "memory" {
  description = "Task memory in MiB"
  type        = number
}

variable "cpu_architecture" {
  description = "ARM64 or X86_64; must match the image"
  type        = string
}

variable "openai_secret_arn" {
  description = "Secret that holds the OpenAI API key"
  type        = string
}

variable "subnet_ids" {
  description = "Private subnets for the tasks"
  type        = list(string)
}

variable "security_group_id" {
  description = "Security group for the tasks"
  type        = string
}

variable "target_group_arn" {
  description = "Target group the tasks register with"
  type        = string
}

variable "listener_arn" {
  description = "Load balancer listener that must exist before the service"
  type        = string
}

variable "request_count_label" {
  description = "ALB and target group label for request-count scaling"
  type        = string
}

variable "min_tasks" {
  description = "Fewest tasks to run"
  type        = number
}

variable "max_tasks" {
  description = "Most tasks to run"
  type        = number
}

variable "cpu_target_percent" {
  description = "Average CPU to keep the tasks at"
  type        = number
}

variable "requests_per_task" {
  description = "Requests per task per minute before scaling out"
  type        = number
}

variable "log_retention_days" {
  description = "Days to keep the app logs"
  type        = number
}
