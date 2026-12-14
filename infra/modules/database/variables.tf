variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_ids" {
  description = "Data-tier subnets (no route to the internet), at least two AZs."
  type        = list(string)
}

variable "kms_key_arn" {
  type = string
}

variable "engine" {
  description = "sqlserver-ex (Express: free tier, no Multi-AZ, 10 GB per database), sqlserver-web or sqlserver-se (Standard: Multi-AZ)."
  type        = string
  default     = "sqlserver-ex"
}

variable "major_version" {
  description = "SQL Server major version: 16.00 = SQL Server 2022."
  type        = string
  default     = "16.00"
}

variable "instance_class" {
  type    = string
  default = "db.t3.micro"
}

variable "allocated_storage_gb" {
  type    = number
  default = 20
}

variable "max_allocated_storage_gb" {
  description = "Storage autoscaling ceiling."
  type        = number
  default     = 50
}

variable "multi_az" {
  description = "Synchronous standby in a second AZ, automatic fail-over (not available on Express and Web)."
  type        = bool
  default     = false
}

variable "backup_retention_days" {
  type    = number
  default = 7
}

variable "deletion_protection" {
  type    = bool
  default = true
}

variable "database_name" {
  description = "Database the application creates its schema in (EF Core creates it on first start)."
  type        = string
  default     = "Aegis"
}
