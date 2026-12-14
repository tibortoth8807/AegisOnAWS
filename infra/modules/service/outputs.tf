output "alb_dns_name" {
  value = aws_lb.this.dns_name
}

output "alb_arn_suffix" {
  value = aws_lb.this.arn_suffix
}

output "target_group_arn_suffix" {
  value = aws_lb_target_group.api.arn_suffix
}

output "origin_secret" {
  description = "Header value CloudFront sends to the ALB."
  value       = random_password.origin.result
  sensitive   = true
}

output "origin_protocol" {
  value = var.certificate_arn == null ? "http-only" : "https-only"
}

output "cluster_name" {
  value = aws_ecs_cluster.this.name
}

output "service_name" {
  value = aws_ecs_service.api.name
}

output "task_family" {
  value = aws_ecs_task_definition.api.family
}

output "task_security_group_id" {
  value = aws_security_group.task.id
}

output "task_role_arns" {
  description = "Roles the deploy pipeline has to pass to ECS (iam:PassRole)."
  value       = [aws_iam_role.execution.arn, aws_iam_role.task.arn]
}

output "log_group_name" {
  value = aws_cloudwatch_log_group.api.name
}
