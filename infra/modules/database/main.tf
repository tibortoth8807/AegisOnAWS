# RDS for SQL Server – Aegis uses EF Core with the SqlServer provider, so the database it already runs on.
#
# The password: Terraform generates it and stores the whole connection string in Secrets Manager; ECS injects the
# secret as ConnectionStrings__Aegis. Trade-off (see docs/decisions.md): the password is in the Terraform state,
# which is why the state bucket is KMS-encrypted and only the pipeline roles can read it. RDS-managed passwords
# rotate automatically but cannot be turned into a .NET connection string without code in the container.

resource "random_password" "master" {
  length  = 32
  special = false # no characters that need escaping in a connection string
}

resource "aws_security_group" "db" {
  name        = "${var.name}-db"
  description = "SQL Server; ingress added by the service module"
  vpc_id      = var.vpc_id
  tags        = { Name = "${var.name}-db" }
}

# The ingress rule from the application is added by the service module (it owns the task security group):
# the database exists first, the service second – no dependency cycle.

resource "aws_db_subnet_group" "this" {
  name       = var.name
  subnet_ids = var.subnet_ids
}

# newest minor version of the chosen major version, and its parameter group family
data "aws_rds_engine_version" "this" {
  engine  = var.engine
  version = var.major_version
  latest  = true
}

resource "aws_db_parameter_group" "this" {
  name   = "${var.name}-${var.engine}"
  family = data.aws_rds_engine_version.this.parameter_group_family
  parameter {
    name         = "rds.force_ssl" # TLS for every connection
    value        = "1"
    apply_method = "pending-reboot"
  }
}

resource "aws_db_instance" "this" {
  identifier                 = var.name
  engine                     = var.engine
  engine_version             = data.aws_rds_engine_version.this.version_actual
  license_model              = "license-included"
  instance_class             = var.instance_class
  allocated_storage          = var.allocated_storage_gb
  max_allocated_storage      = var.max_allocated_storage_gb
  storage_type               = "gp3"
  storage_encrypted          = true
  kms_key_id                 = var.kms_key_arn
  username                   = "aegis_admin"
  password                   = random_password.master.result
  db_subnet_group_name       = aws_db_subnet_group.this.name
  vpc_security_group_ids     = [aws_security_group.db.id]
  parameter_group_name       = aws_db_parameter_group.this.name
  publicly_accessible        = false
  multi_az                   = var.multi_az
  backup_retention_period    = var.backup_retention_days
  backup_window              = "02:00-03:00"
  maintenance_window         = "sun:03:30-sun:04:30"
  copy_tags_to_snapshot      = true
  deletion_protection        = var.deletion_protection
  skip_final_snapshot        = !var.deletion_protection
  final_snapshot_identifier  = var.deletion_protection ? "${var.name}-final" : null
  auto_minor_version_upgrade = true
  apply_immediately          = !var.deletion_protection

  enabled_cloudwatch_logs_exports = ["error"]

  lifecycle {
    ignore_changes = [engine_version] # minor upgrades happen in the maintenance window
  }
}

resource "aws_secretsmanager_secret" "connection_string" {
  name                    = "${var.name}/connection-string"
  description             = "ADO.NET connection string of the Aegis database (injected into ECS as ConnectionStrings__Aegis)"
  kms_key_id              = var.kms_key_arn
  recovery_window_in_days = var.deletion_protection ? 30 : 0
}

resource "aws_secretsmanager_secret_version" "connection_string" {
  secret_id     = aws_secretsmanager_secret.connection_string.id
  secret_string = "Server=${aws_db_instance.this.address},${aws_db_instance.this.port};Database=${var.database_name};User Id=${aws_db_instance.this.username};Password=${random_password.master.result};Encrypt=True;TrustServerCertificate=True"
}
