# KMS key, alert topic, GuardDuty, budget. Account-wide settings are owned by dev (same account).
include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  account = read_terragrunt_config(find_in_parent_folders("account.hcl")).locals
  modules = "${dirname(find_in_parent_folders("root.hcl"))}/../modules"
}

terraform {
  source = "${local.modules}//security"
}

inputs = {
  alert_email             = local.account.alert_email
  monthly_budget_usd      = local.env.monthly_budget_usd
  enable_guardduty        = true
  enable_account_settings = false
}
