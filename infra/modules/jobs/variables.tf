variable "name" {
  type = string
}

variable "source_dir" {
  description = "Directory of the Lambda code (lambda/daily-jobs)."
  type        = string
}

variable "api_base_url" {
  description = "Where the Aegis API answers, e.g. the CloudFront URL."
  type        = string
}

variable "admin_user" {
  description = "Employee number the job runs as (Aegis demo sign-in: X-Aegis-User). With real sign-in: a client-credentials token instead."
  type        = string
  default     = "E10007"
}

variable "schedule_expression" {
  description = "When the daily jobs run."
  type        = string
  default     = "cron(0 3 * * ? *)"
}

variable "schedule_timezone" {
  type    = string
  default = "Europe/Budapest"
}

variable "enable_schedule" {
  type    = bool
  default = true
}

variable "enable_api" {
  description = "HTTP API (API Gateway) to run the jobs on demand, IAM-authorised (SigV4)."
  type        = bool
  default     = true
}

variable "kms_key_arn" {
  type    = string
  default = null
}

variable "alert_topic_arn" {
  type    = string
  default = null
}

variable "log_retention_days" {
  type    = number
  default = 30
}
