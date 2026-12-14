output "role_arns" {
  description = "Put these into the GitHub repository variables (AWS_PLAN_ROLE, AWS_APPLY_ROLE)."
  value       = { for k, r in aws_iam_role.this : k => r.arn }
}

output "provider_arn" {
  value = local.provider_arn
}
