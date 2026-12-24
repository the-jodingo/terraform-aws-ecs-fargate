variable "name" {
  description = "Name prefix for every resource"
  type        = string
}

variable "vpc_id" {
  description = "VPC to create the security groups in"
  type        = string
}

variable "container_port" {
  description = "Port the container listens on"
  type        = number
}

variable "allowed_cidrs" {
  description = "IPv4 CIDR ranges that may call the load balancer"
  type        = set(string)
}
