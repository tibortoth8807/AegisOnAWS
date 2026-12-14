# GitHub Actions trust (OIDC) and the plan/apply roles. Applied once by hand, then the pipeline uses them.
include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  account = read_terragrunt_config(find_in_parent_folders("account.hcl")).locals
  modules = "${dirname(find_in_parent_folders("root.hcl"))}/../modules"
}

terraform {
  source = "${local.modules}//github-oidc"
}

inputs = {
  infra_repo        = "${local.account.github_owner}/${local.account.infra_repo}"
  state_bucket      = local.account.state_bucket
  state_kms_key_arn = local.account.state_kms_key_arn
}
