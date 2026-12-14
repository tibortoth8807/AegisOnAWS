variable "name" {
  type = string
}

variable "environment" {
  description = "GitHub environment allowed to assume the role (dev, prod)."
  type        = string
}

variable "repositories" {
  description = "owner/name of the repositories whose workflows deploy (the app repo, and this repo for the frontend)."
  type        = list(string)
}

variable "oidc_provider_arn" {
  type = string
}

variable "ecr_repository_arns" {
  type = list(string)
}

variable "cluster_name" {
  type = string
}

variable "service_name" {
  type = string
}

variable "task_role_arns" {
  type = list(string)
}

variable "frontend_bucket_arn" {
  type = string
}

variable "distribution_arn" {
  type = string
}
