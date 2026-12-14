# RDS for SQL Server in the data subnets.
include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  account = read_terragrunt_config(find_in_parent_folders("account.hcl")).locals
  modules = "${dirname(find_in_parent_folders("root.hcl"))}/../modules"
}

terraform {
  source = "${local.modules}//database"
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

inputs = {
  vpc_id                = dependency.network.outputs.vpc_id
  subnet_ids            = dependency.network.outputs.data_subnet_ids
  kms_key_arn           = dependency.security.outputs.kms_key_arn
  engine                = "sqlserver-ex" # Express keeps the demo affordable; real prod: "sqlserver-se" with multi_az = true
  instance_class        = "db.t3.small"
  multi_az              = false
  backup_retention_days = 14
  deletion_protection   = true
}
