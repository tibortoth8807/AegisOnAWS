# prod: high availability where it matters – NAT per AZ, interface endpoints, RDS, two to four tasks.
locals {
  environment         = "prod"
  cidr                = "10.30.0.0/16"
  nat_mode            = "per_az"
  interface_endpoints = true
  desired_count       = 2
  max_count           = 4
  monthly_budget_usd  = 250
  initial_image_tag   = get_env("AEGIS_IMAGE_TAG", "initial")
}
