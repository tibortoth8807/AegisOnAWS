# React build in S3, CloudFront in front of everything.
include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  account = read_terragrunt_config(find_in_parent_folders("account.hcl")).locals
  modules = "${dirname(find_in_parent_folders("root.hcl"))}/../modules"
}

terraform {
  source = "${local.modules}//frontend"
}

dependency "service" {
  config_path = "../service"
  mock_outputs = {
    alb_dns_name            = "mock.eu-central-1.elb.amazonaws.com"
    alb_arn_suffix          = "app/mock/0"
    target_group_arn_suffix = "targetgroup/mock/0"
    origin_secret           = "mock"
    origin_protocol         = "http-only"
    cluster_name            = "mock"
    service_name            = "api"
    task_role_arns          = ["arn:aws:iam::123456789012:role/mock"]
    log_group_name          = "/ecs/mock"
    task_security_group_id  = "sg-00000000"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan"]
}

inputs = {
  alb_dns_name    = dependency.service.outputs.alb_dns_name
  origin_secret   = dependency.service.outputs.origin_secret
  origin_protocol = dependency.service.outputs.origin_protocol
  force_destroy   = false
}
