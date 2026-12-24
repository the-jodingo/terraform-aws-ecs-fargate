variable "name" {
  description = "Name prefix for every resource"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC (a /16 is expected)"
  type        = string
}

variable "az_count" {
  description = "Number of Availability Zones"
  type        = number
}

variable "single_nat_gateway" {
  description = "One shared NAT gateway (true) or one per AZ (false)"
  type        = bool
}

variable "flow_log_retention_days" {
  description = "Days to keep VPC flow logs"
  type        = number
}

variable "flow_log_traffic_type" {
  description = "Traffic to log: ACCEPT, REJECT, or ALL"
  type        = string
  default     = "REJECT"
}
