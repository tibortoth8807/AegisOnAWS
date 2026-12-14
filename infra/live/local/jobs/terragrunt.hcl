include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  account = read_terragrunt_config(find_in_parent_folders("account.hcl")).locals
  modules = "${dirname(find_in_parent_folders("root.hcl"))}/../modules"
}

terraform {
  source = "${local.modules}//jobs"
}

dependency "security" {
  config_path = "../security"
  mock_outputs = {
    kms_key_arn     = "arn:aws:kms:eu-central-1:123456789012:key/00000000-0000-0000-0000-000000000000"
    alert_topic_arn = "arn:aws:sns:eu-central-1:123456789012:mock"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan"]
}

inputs = {
  enable_api      = false # HTTP APIs (API Gateway v2) are a LocalStack Pro feature
  source_dir      = "${dirname(find_in_parent_folders("root.hcl"))}/../../lambda/daily-jobs"
  api_base_url    = "http://host.docker.internal:8080" # Aegis running on your machine (dotnet run)
  alert_topic_arn = dependency.security.outputs.alert_topic_arn
  kms_key_arn     = null # LocalStack logs ignore the key
}
