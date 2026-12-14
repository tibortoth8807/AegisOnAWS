# The role the deploy workflows assume for this environment (GitHub environment "prod").
include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  account = read_terragrunt_config(find_in_parent_folders("account.hcl")).locals
  modules = "${dirname(find_in_parent_folders("root.hcl"))}/../modules"
}

terraform {
  source = "${local.modules}//deploy-role"
}

dependency "oidc" {
  config_path = "../../global/github-oidc"
  mock_outputs = {
    provider_arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan"]
}

dependency "ecr" {
  config_path = "../../global/ecr"
  mock_outputs = {
    repository_urls = { "aegis-api" = "123456789012.dkr.ecr.eu-central-1.amazonaws.com/aegis-api" }
    repository_arns = { "aegis-api" = "arn:aws:ecr:eu-central-1:123456789012:repository/aegis-api" }
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan"]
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

inputs = {
  repositories        = ["${local.account.github_owner}/${local.account.app_repo}", "${local.account.github_owner}/${local.account.infra_repo}"]
  oidc_provider_arn   = dependency.oidc.outputs.provider_arn
  ecr_repository_arns = values(dependency.ecr.outputs.repository_arns)
  cluster_name        = dependency.service.outputs.cluster_name
  service_name        = dependency.service.outputs.service_name
  task_role_arns      = dependency.service.outputs.task_role_arns
  frontend_bucket_arn = dependency.frontend.outputs.bucket_arn
  distribution_arn    = dependency.frontend.outputs.distribution_arn
}
