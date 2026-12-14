variable "name" {
  description = "Prefix of every resource name, e.g. aegis-dev."
  type        = string
}

variable "cidr" {
  description = "CIDR block of the VPC. /16 gives room for three tiers of /24 subnets per availability zone."
  type        = string
  default     = "10.20.0.0/16"
}

variable "az_count" {
  description = "Availability zones to spread the subnets over."
  type        = number
  default     = 2
  validation {
    condition     = var.az_count >= 2 && var.az_count <= 3
    error_message = "Use 2 or 3 availability zones (load balancers and RDS subnet groups need at least 2)."
  }
}

variable "nat_mode" {
  description = "none (no outbound internet from private subnets), single (one NAT gateway, cheaper, one AZ is a single point of failure) or per_az (one per AZ)."
  type        = string
  default     = "single"
  validation {
    condition     = contains(["none", "single", "per_az"], var.nat_mode)
    error_message = "nat_mode must be none, single or per_az."
  }
}

variable "enable_interface_endpoints" {
  description = "Interface endpoints for ECR, CloudWatch Logs, Secrets Manager and STS: traffic stays in the VPC (and less NAT data). About 7 USD per endpoint per AZ and month."
  type        = bool
  default     = false
}

variable "enable_flow_logs" {
  description = "VPC flow logs to CloudWatch Logs (security investigations, Well-Architected SEC 4)."
  type        = bool
  default     = true
}

variable "kms_key_arn" {
  description = "KMS key that encrypts the flow log group. Null = AWS managed encryption."
  type        = string
  default     = null
}

variable "log_retention_days" {
  type    = number
  default = 30
}
