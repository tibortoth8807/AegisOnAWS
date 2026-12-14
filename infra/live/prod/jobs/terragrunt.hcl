# Daily jobs: EventBridge Scheduler -> Lambda -> API; on demand through API Gateway.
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

dependency "frontend" {
  config_path = "../frontend"
  mock_outputs = {
    url              = "https://mock.cloudfront.net"
    distribution_id  = "EMOCK"
    distribution_arn = "arn:aws:cloudfront::123456789012:distribution/EMOCK"
    bucket_name      = "mock"
    bucket_arn       = "arn:aws:s3:::mock"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan"]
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
  source_dir      = "${dirname(find_in_parent_folders("root.hcl"))}/../../lambda/daily-jobs"
  api_base_url    = dependency.frontend.outputs.url
  kms_key_arn     = dependency.security.outputs.kms_key_arn
  alert_topic_arn = dependency.security.outputs.alert_topic_arn
}
