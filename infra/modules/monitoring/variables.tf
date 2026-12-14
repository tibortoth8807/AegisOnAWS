variable "name" {
  type = string
}

variable "alert_topic_arn" {
  type = string
}

variable "alb_arn_suffix" {
  type = string
}

variable "target_group_arn_suffix" {
  type = string
}

variable "cluster_name" {
  type = string
}

variable "service_name" {
  type = string
}

variable "log_group_name" {
  description = "Log group of the API, for the error-log metric."
  type        = string
}

variable "db_instance_id" {
  description = "RDS instance; null when the environment runs SQLite on EFS."
  type        = string
  default     = null
}

variable "distribution_id" {
  description = "CloudFront distribution (its metrics live in us-east-1)."
  type        = string
}

variable "lambda_function_name" {
  type    = string
  default = null
}
