# CloudWatch alarms and dashboard.
include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  account = read_terragrunt_config(find_in_parent_folders("account.hcl")).locals
  modules = "${dirname(find_in_parent_folders("root.hcl"))}/../modules"
}

terraform {
  source = "${local.modules}//monitoring"
}

dependency "security" {
  config_path = "../security"
  mock_outputs = {
    kms_key_arn     = "arn:aws:kms:eu-central-1:123456789012:key/00000000-0000-0000-0000-000000000000"
    alert_topic_arn = "arn:aws:sns:eu-central-1:123456789012:mock"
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

dependency "jobs" {
  config_path = "../jobs"
  mock_outputs = {
    function_name = "mock"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan"]
}

dependency "database" {
  config_path = "../database"
  mock_outputs = {
    connection_string_secret_arn = "arn:aws:secretsmanager:eu-central-1:123456789012:secret:mock"
    instance_id                  = "mock"
    security_group_id            = "sg-11111111"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan"]
}

inputs = {
  alert_topic_arn         = dependency.security.outputs.alert_topic_arn
  alb_arn_suffix          = dependency.service.outputs.alb_arn_suffix
  target_group_arn_suffix = dependency.service.outputs.target_group_arn_suffix
  cluster_name            = dependency.service.outputs.cluster_name
  service_name            = dependency.service.outputs.service_name
  log_group_name          = dependency.service.outputs.log_group_name
  distribution_id         = dependency.frontend.outputs.distribution_id
  lambda_function_name    = dependency.jobs.outputs.function_name
  db_instance_id          = dependency.database.outputs.instance_id
}
