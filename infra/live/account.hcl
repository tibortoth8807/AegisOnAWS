# One AWS account for this portfolio project (a real landing zone has one account per environment – see docs/decisions.md).
# Fill in after running infra/bootstrap.
locals {
  account_id        = "123456789012"
  region            = "eu-central-1" # Frankfurt: the closest region to Budapest with every service used here
  state_bucket      = "aegis-tfstate-123456789012"
  state_kms_key_arn = "arn:aws:kms:eu-central-1:123456789012:key/00000000-0000-0000-0000-000000000000" # key ARN, not the alias: IAM policies match key ARNs
  alert_email       = "you@example.com"
  github_owner      = "tibortoth8807"
  infra_repo        = "AegisOnAWS"
  app_repo          = "Aegis"
}
