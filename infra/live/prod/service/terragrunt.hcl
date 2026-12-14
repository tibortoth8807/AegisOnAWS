# The Aegis API on ECS Fargate behind an ALB.
include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  account = read_terragrunt_config(find_in_parent_folders("account.hcl")).locals
  modules = "${dirname(find_in_parent_folders("root.hcl"))}/../modules"
}

terraform {
  source = "${local.modules}//service"
}

dependency "network" {
  config_path = "../network"
  mock_outputs = {
    vpc_id            = "vpc-00000000"
    vpc_cidr          = "10.20.0.0/16"
    public_subnet_ids = ["subnet-a", "subnet-b"]
    app_subnet_ids    = ["subnet-c", "subnet-d"]
    data_subnet_ids   = ["subnet-e", "subnet-f"]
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

dependency "ecr" {
  config_path = "../../global/ecr"
  mock_outputs = {
    repository_urls = { "aegis-api" = "123456789012.dkr.ecr.eu-central-1.amazonaws.com/aegis-api" }
    repository_arns = { "aegis-api" = "arn:aws:ecr:eu-central-1:123456789012:repository/aegis-api" }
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
  vpc_id                       = dependency.network.outputs.vpc_id
  public_subnet_ids            = dependency.network.outputs.public_subnet_ids
  app_subnet_ids               = dependency.network.outputs.app_subnet_ids
  kms_key_arn                  = dependency.security.outputs.kms_key_arn
  image                        = "${dependency.ecr.outputs.repository_urls["aegis-api"]}:${local.env.initial_image_tag}"
  desired_count                = local.env.desired_count
  max_count                    = local.env.max_count
  connection_string_secret_arn = dependency.database.outputs.connection_string_secret_arn
  database_security_group_id   = dependency.database.outputs.security_group_id
  cpu                          = 1024
  memory                       = 2048
  enable_execute_command       = false
  log_retention_days           = 90
}
