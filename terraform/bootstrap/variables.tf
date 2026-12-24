variable "aws_region" {
  description = "Region for the state bucket (use the same region as the main stack)"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Name of the image repository and prefix for the state bucket and secret"
  type        = string
  default     = "rag-api"
}
