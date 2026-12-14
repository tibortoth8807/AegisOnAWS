variable "repositories" {
  description = "Repository names, e.g. [\"aegis-api\"]."
  type        = list(string)
}

variable "keep_images" {
  description = "Images kept per repository; older ones are expired."
  type        = number
  default     = 30
}
