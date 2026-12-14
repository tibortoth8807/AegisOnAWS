# Shared image repository: one image, promoted from dev to prod.
include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  account = read_terragrunt_config(find_in_parent_folders("account.hcl")).locals
  modules = "${dirname(find_in_parent_folders("root.hcl"))}/../modules"
}

terraform {
  source = "${local.modules}//ecr"
}

inputs = {
  repositories = ["aegis-api"]
}
