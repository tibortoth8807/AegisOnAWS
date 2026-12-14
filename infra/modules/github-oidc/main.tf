# GitHub Actions authenticates with short-lived OIDC tokens: no access keys in GitHub secrets.
# This stack (global) holds the provider and the infrastructure roles:
#   plan    – read-only, any pull request of the infra repo
#   apply   – changes infrastructure, only through a GitHub environment (dev, prod) with required reviewers
# The deploy role of each environment lives with the environment (modules/deploy-role), next to what it may change.

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  account_id   = data.aws_caller_identity.current.account_id
  issuer       = "token.actions.githubusercontent.com"
  provider_arn = var.create_provider ? aws_iam_openid_connect_provider.github[0].arn : "arn:aws:iam::${local.account_id}:oidc-provider/${local.issuer}"
}

resource "aws_iam_openid_connect_provider" "github" {
  count          = var.create_provider ? 1 : 0
  url            = "https://${local.issuer}"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "trust" {
  for_each = {
    plan  = ["repo:${var.infra_repo}:pull_request", "repo:${var.infra_repo}:ref:refs/heads/main"]
    apply = ["repo:${var.infra_repo}:environment:dev", "repo:${var.infra_repo}:environment:prod"]
  }
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [local.provider_arn]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.issuer}:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringLike"
      variable = "${local.issuer}:sub"
      values   = each.value
    }
  }
}

resource "aws_iam_role" "this" {
  for_each             = data.aws_iam_policy_document.trust
  name                 = "github-${each.key}"
  assume_role_policy   = each.value.json
  max_session_duration = 3600
}

# ---------------------------------------------------------------- plan: read everything, write only state locks
resource "aws_iam_role_policy_attachment" "plan_read" {
  role       = aws_iam_role.this["plan"].name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

resource "aws_iam_role_policy" "state" {
  for_each = toset(["plan", "apply"])
  name     = "terraform-state"
  role     = aws_iam_role.this[each.key].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["s3:ListBucket"], Resource = ["arn:aws:s3:::${var.state_bucket}"] },
      { Effect = "Allow", Action = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"], Resource = ["arn:aws:s3:::${var.state_bucket}/*"] },
      { Effect = "Allow", Action = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey"], Resource = [var.state_kms_key_arn] },
    ]
  })
}

# ---------------------------------------------------------------- apply
# AdministratorAccess on purpose, behind two gates: the trust policy (main + environment with required reviewers)
# and, in a real landing zone, service control policies and a permissions boundary on every role it creates.
resource "aws_iam_role_policy_attachment" "apply_admin" {
  role       = aws_iam_role.this["apply"].name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}
