variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "public_subnet_ids" {
  description = "Subnets of the load balancer."
  type        = list(string)
}

variable "app_subnet_ids" {
  description = "Private subnets of the tasks."
  type        = list(string)
}

variable "image" {
  description = "Initial container image (repository:tag). The app pipeline deploys new images afterwards; Terraform ignores the change."
  type        = string
}

variable "cpu" {
  type    = number
  default = 512
}

variable "memory" {
  type    = number
  default = 1024
}

variable "desired_count" {
  type    = number
  default = 2
}

variable "max_count" {
  description = "Autoscaling ceiling (CPU target tracking)."
  type        = number
  default     = 4
}

variable "kms_key_arn" {
  type = string
}

variable "log_retention_days" {
  type    = number
  default = 30
}

variable "connection_string_secret_arn" {
  description = "Secrets Manager secret with the SQL Server connection string. Null together with sqlite_on_efs = true."
  type        = string
  default     = null
}

variable "database_security_group_id" {
  description = "Security group of the database; the service opens 1433 in it for its tasks."
  type        = string
  default     = null
}

variable "sqlite_on_efs" {
  description = "Cheapest environment: SQLite on an encrypted EFS volume instead of RDS. One task only (SQLite on NFS does not take concurrent writers)."
  type        = bool
  default     = false
}

variable "certificate_arn" {
  description = "ACM certificate for HTTPS on the load balancer. Null = HTTP between CloudFront and the ALB (inside AWS, protected by the origin header and prefix list)."
  type        = string
  default     = null
}

variable "environment" {
  description = "Extra environment variables of the container."
  type        = map(string)
  default     = {}
}

variable "enable_execute_command" {
  description = "ECS Exec (a shell in a running task via SSM, audited) – handy in dev, off in prod."
  type        = bool
  default     = false
}
