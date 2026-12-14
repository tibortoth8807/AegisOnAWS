variable "name" {
  type = string
}

variable "alb_dns_name" {
  description = "Origin of /api/* and /health."
  type        = string
}

variable "origin_protocol" {
  description = "http-only or https-only (when the ALB has a certificate)."
  type        = string
  default     = "http-only"
}

variable "origin_secret" {
  description = "Value of the X-Origin-Verify header the ALB requires."
  type        = string
  sensitive   = true
}

variable "aliases" {
  description = "Custom domain names (need certificate_arn in us-east-1). Empty = the cloudfront.net name."
  type        = list(string)
  default     = []
}

variable "certificate_arn" {
  description = "ACM certificate in us-east-1 for the aliases."
  type        = string
  default     = null
}

variable "price_class" {
  description = "PriceClass_100 = edge locations in Europe and North America only (cheapest, fine for a European audience)."
  type        = string
  default     = "PriceClass_100"
}

variable "force_destroy" {
  description = "Allow terraform destroy to empty the bucket (dev)."
  type        = bool
  default     = false
}
