variable "infra_repo" {
  description = "owner/name of this repository (infrastructure pipeline)."
  type        = string
}

variable "state_bucket" {
  description = "Terraform state bucket (the plan role reads it and writes lock files)."
  type        = string
}

variable "state_kms_key_arn" {
  type = string
}

variable "create_provider" {
  description = "The GitHub OIDC provider exists once per account."
  type        = bool
  default     = true
}
