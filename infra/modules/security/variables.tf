variable "name" {
  type = string
}

variable "environment" {
  description = "Value of the Environment tag (the budget only counts this environment)."
  type        = string
}

variable "alert_email" {
  description = "Receives alarms, GuardDuty findings and budget warnings (confirm the SNS subscription mail)."
  type        = string
}

variable "enable_guardduty" {
  description = "Threat detection. In a multi-account landing zone GuardDuty is enabled once, organisation-wide, from the security account."
  type        = bool
  default     = true
}

variable "guardduty_min_severity" {
  description = "Findings at or above this severity are sent to the alert topic (4 = medium, 7 = high)."
  type        = number
  default     = 7
}

variable "monthly_budget_usd" {
  description = "Mail when the forecast passes 80 % or actual cost passes 100 % of this. 0 = no budget."
  type        = number
  default     = 50
}

variable "enable_account_settings" {
  description = "Account-wide guard rails (S3 public access block, EBS encryption by default). Once per account – off in the second environment of the same account."
  type        = bool
  default     = true
}
