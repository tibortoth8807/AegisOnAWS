variable "name" {
  type = string
}

variable "kubernetes_version" {
  type    = string
  default = "1.33"
}

variable "subnet_ids" {
  description = "Private app subnets for the control plane ENIs and the nodes."
  type        = list(string)
}

variable "kms_key_arn" {
  description = "Envelope encryption of Kubernetes secrets."
  type        = string
}

variable "node_instance_types" {
  type    = list(string)
  default = ["t3.medium"]
}

variable "node_count" {
  type    = number
  default = 2
}

variable "admin_principal_arns" {
  description = "IAM roles/users that get cluster admin through EKS access entries."
  type        = list(string)
  default     = []
}

variable "public_endpoint_cidrs" {
  description = "Who may reach the API server endpoint. Empty = private endpoint only."
  type        = list(string)
  default     = []
}
