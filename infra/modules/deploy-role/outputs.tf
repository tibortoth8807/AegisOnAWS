output "role_arn" {
  description = "GitHub environment variable AWS_DEPLOY_ROLE of this environment."
  value       = aws_iam_role.deploy.arn
}
