# Shared by every unit: remote state, the AWS provider, default tags.
# A unit is one Terraform root module instance: live/<environment>/<component>/terragrunt.hcl.
locals {
  account     = read_terragrunt_config(find_in_parent_folders("account.hcl")).locals
  env         = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  environment = local.env.environment
  localstack  = try(local.env.localstack, false)

  backend_s3 = <<-EOT
    terraform {
      backend "s3" {
        bucket       = "${local.account.state_bucket}"
        key          = "${path_relative_to_include()}/terraform.tfstate"
        region       = "${local.account.region}"
        encrypt      = true
        kms_key_id   = "${local.account.state_kms_key_arn}"
        use_lockfile = true
      }
    }
  EOT

  backend_local = <<-EOT
    terraform {
      backend "local" {}
    }
  EOT

  provider_aws = <<-EOT
    provider "aws" {
      region              = "${local.account.region}"
      allowed_account_ids = ["${local.account.account_id}"]
      default_tags {
        tags = {
          Project     = "aegis"
          Environment = "${local.environment}"
          ManagedBy   = "terraform"
          Repository  = "${local.account.github_owner}/${local.account.infra_repo}"
        }
      }
    }
  EOT

  # LocalStack: fake credentials, every service on the edge port
  provider_localstack = <<-EOT
    provider "aws" {
      region                      = "${local.account.region}"
      access_key                  = "test"
      secret_key                  = "test"
      skip_credentials_validation = true
      skip_metadata_api_check     = true
      skip_requesting_account_id  = true
      s3_use_path_style           = true
      endpoints {
        apigateway     = "http://localhost:4566"
        apigatewayv2   = "http://localhost:4566"
        cloudwatch     = "http://localhost:4566"
        ec2            = "http://localhost:4566"
        events         = "http://localhost:4566"
        iam            = "http://localhost:4566"
        kms            = "http://localhost:4566"
        lambda         = "http://localhost:4566"
        logs           = "http://localhost:4566"
        s3             = "http://localhost:4566"
        scheduler      = "http://localhost:4566"
        secretsmanager = "http://localhost:4566"
        sns            = "http://localhost:4566"
        sqs            = "http://localhost:4566"
        sts            = "http://localhost:4566"
      }
      default_tags {
        tags = { Project = "aegis", Environment = "local", ManagedBy = "terraform" }
      }
    }
  EOT
}

generate "backend" {
  path      = "backend.tf"
  if_exists = "overwrite_terragrunt"
  contents  = local.localstack ? local.backend_local : local.backend_s3
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = local.localstack ? local.provider_localstack : local.provider_aws
}

inputs = {
  name        = "aegis-${local.environment}"
  environment = local.environment
}
