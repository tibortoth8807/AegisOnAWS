output "connection_string_secret_arn" {
  value = aws_secretsmanager_secret.connection_string.arn
}

output "instance_id" {
  value = aws_db_instance.this.identifier
}

output "endpoint" {
  value = aws_db_instance.this.address
}

output "security_group_id" {
  value = aws_security_group.db.id
}
