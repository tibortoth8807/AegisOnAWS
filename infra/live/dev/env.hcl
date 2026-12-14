# dev: as cheap as it gets while still the real shape – one NAT gateway, SQLite on EFS instead of RDS, one task.
locals {
  environment         = "dev"
  cidr                = "10.20.0.0/16"
  nat_mode            = "single"
  interface_endpoints = false
  desired_count       = 1
  max_count           = 1
  monthly_budget_usd  = 60
  initial_image_tag   = get_env("AEGIS_IMAGE_TAG", "initial")
}
