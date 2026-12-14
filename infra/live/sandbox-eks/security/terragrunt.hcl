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
  enable_guardduty        = false
  monthly_budget_usd      = 30
  enable_account_settings = false
}
