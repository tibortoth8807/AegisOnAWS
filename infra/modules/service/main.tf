# The Aegis API on ECS Fargate behind an Application Load Balancer.
#
#   CloudFront ──(X-Origin-Verify header)──> ALB (public subnets, only CloudFront's IP ranges)
#              ──> tasks (private subnets, port 8080) ──> RDS / EFS (data subnets)

data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

data "aws_ec2_managed_prefix_list" "cloudfront" {
  name = "com.amazonaws.global.cloudfront.origin-facing"
}

locals {
  container   = "api"
  port        = 8080
  desired     = var.sqlite_on_efs ? 1 : var.desired_count
  max         = var.sqlite_on_efs ? 1 : var.max_count
  secret_arns = compact([var.connection_string_secret_arn])
  base_env = merge({
    ASPNETCORE_FORWARDEDHEADERS_ENABLED = "true" # scheme and client IP from CloudFront/ALB headers
    Jobs__Enabled                       = "false" # the daily jobs run once, from the scheduled Lambda – not in every task
    Database__Seed                      = "true"
    Database__Provider                  = var.sqlite_on_efs ? "Sqlite" : "SqlServer"
  }, var.sqlite_on_efs ? { ConnectionStrings__Aegis = "Data Source=/app/data/aegis.db" } : {})
}

# the shared secret CloudFront sends; requests without it get 403 from the ALB
resource "random_password" "origin" {
  length  = 40
  special = false
}

# ---------------------------------------------------------------- security groups
resource "aws_security_group" "alb" {
  name        = "${var.name}-alb"
  description = "Load balancer: only CloudFront origin-facing addresses"
  vpc_id      = var.vpc_id
  tags        = { Name = "${var.name}-alb" }
}

resource "aws_vpc_security_group_ingress_rule" "alb_from_cloudfront" {
  for_each          = toset(var.certificate_arn == null ? ["80"] : ["80", "443"])
  security_group_id = aws_security_group.alb.id
  prefix_list_id    = data.aws_ec2_managed_prefix_list.cloudfront.id
  from_port         = tonumber(each.key)
  to_port           = tonumber(each.key)
  ip_protocol       = "tcp"
  description       = "From CloudFront"
}

resource "aws_vpc_security_group_egress_rule" "alb_to_tasks" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.task.id
  from_port                    = local.port
  to_port                      = local.port
  ip_protocol                  = "tcp"
  description                  = "To the tasks"
}

resource "aws_security_group" "task" {
  name        = "${var.name}-task"
  description = "API tasks: only from the load balancer"
  vpc_id      = var.vpc_id
  tags        = { Name = "${var.name}-task" }
}

resource "aws_vpc_security_group_ingress_rule" "task_from_alb" {
  security_group_id            = aws_security_group.task.id
  referenced_security_group_id = aws_security_group.alb.id
  from_port                    = local.port
  to_port                      = local.port
  ip_protocol                  = "tcp"
  description                  = "From the load balancer"
}

resource "aws_vpc_security_group_egress_rule" "task_out" {
  security_group_id = aws_security_group.task.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
  description       = "Database, ECR, Secrets Manager, LDAP and mail through NAT or endpoints"
}

resource "aws_vpc_security_group_ingress_rule" "db_from_tasks" {
  count                        = var.database_security_group_id == null ? 0 : 1
  security_group_id            = var.database_security_group_id
  referenced_security_group_id = aws_security_group.task.id
  from_port                    = 1433
  to_port                      = 1433
  ip_protocol                  = "tcp"
  description                  = "SQL Server from the API tasks"
}

# ---------------------------------------------------------------- load balancer
resource "aws_lb" "this" {
  name                       = substr("${var.name}-alb", 0, 32)
  load_balancer_type         = "application"
  internal                   = false
  subnets                    = var.public_subnet_ids
  security_groups            = [aws_security_group.alb.id]
  drop_invalid_header_fields = true
  enable_deletion_protection = false
  idle_timeout               = 60
}

resource "aws_lb_target_group" "api" {
  name                 = substr("${var.name}-api", 0, 32)
  port                 = local.port
  protocol             = "HTTP"
  target_type          = "ip"
  vpc_id               = var.vpc_id
  deregistration_delay = 30
  health_check {
    path                = "/health"
    matcher             = "200"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.this.arn
  port              = 80
  protocol          = "HTTP"
  default_action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      message_body = "Forbidden"
      status_code  = "403"
    }
  }
}

resource "aws_lb_listener_rule" "from_cloudfront" {
  listener_arn = aws_lb_listener.http.arn
  priority     = 10
  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.api.arn
  }
  condition {
    http_header {
      http_header_name = "X-Origin-Verify"
      values           = [random_password.origin.result]
    }
  }
}

resource "aws_lb_listener" "https" {
  count             = var.certificate_arn == null ? 0 : 1
  load_balancer_arn = aws_lb.this.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.certificate_arn
  default_action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      message_body = "Forbidden"
      status_code  = "403"
    }
  }
}

resource "aws_lb_listener_rule" "https_from_cloudfront" {
  count        = var.certificate_arn == null ? 0 : 1
  listener_arn = aws_lb_listener.https[0].arn
  priority     = 10
  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.api.arn
  }
  condition {
    http_header {
      http_header_name = "X-Origin-Verify"
      values           = [random_password.origin.result]
    }
  }
}

# ---------------------------------------------------------------- IAM
data "aws_iam_policy_document" "ecs_tasks_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

# execution role: what ECS needs to start the task (pull the image, write logs, read the secret)
resource "aws_iam_role" "execution" {
  name               = "${var.name}-task-execution"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_assume.json
}

resource "aws_iam_role_policy_attachment" "execution" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "execution_secrets" {
  count = length(local.secret_arns) > 0 ? 1 : 0
  name  = "read-connection-string"
  role  = aws_iam_role.execution.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["secretsmanager:GetSecretValue"], Resource = local.secret_arns },
      { Effect = "Allow", Action = ["kms:Decrypt"], Resource = [var.kms_key_arn] },
    ]
  })
}

# task role: what the application itself may do – nothing, except ECS Exec and EFS when switched on
resource "aws_iam_role" "task" {
  name               = "${var.name}-task"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_assume.json
}

resource "aws_iam_role_policy" "task_exec" {
  count = var.enable_execute_command ? 1 : 0
  name  = "ecs-exec"
  role  = aws_iam_role.task.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["ssmmessages:CreateControlChannel", "ssmmessages:CreateDataChannel", "ssmmessages:OpenControlChannel", "ssmmessages:OpenDataChannel"]
      Resource = "*"
    }]
  })
}

# ---------------------------------------------------------------- EFS (sqlite_on_efs)
resource "aws_efs_file_system" "data" {
  count            = var.sqlite_on_efs ? 1 : 0
  encrypted        = true
  kms_key_id       = var.kms_key_arn
  performance_mode = "generalPurpose"
  throughput_mode  = "elastic"
  lifecycle_policy {
    transition_to_ia = "AFTER_30_DAYS"
  }
  tags = { Name = "${var.name}-data" }
}

resource "aws_security_group" "efs" {
  count       = var.sqlite_on_efs ? 1 : 0
  name        = "${var.name}-efs"
  description = "NFS from the tasks"
  vpc_id      = var.vpc_id
  ingress {
    description     = "NFS from the tasks"
    from_port       = 2049
    to_port         = 2049
    protocol        = "tcp"
    security_groups = [aws_security_group.task.id]
  }
  tags = { Name = "${var.name}-efs" }
}

resource "aws_efs_mount_target" "data" {
  count           = var.sqlite_on_efs ? length(var.app_subnet_ids) : 0
  file_system_id  = aws_efs_file_system.data[0].id
  subnet_id       = var.app_subnet_ids[count.index]
  security_groups = [aws_security_group.efs[0].id]
}

# the .NET images run as user "app" (UID 1654): the access point creates /aegis owned by it
resource "aws_efs_access_point" "data" {
  count          = var.sqlite_on_efs ? 1 : 0
  file_system_id = aws_efs_file_system.data[0].id
  posix_user {
    uid = 1654
    gid = 1654
  }
  root_directory {
    path = "/aegis"
    creation_info {
      owner_uid   = 1654
      owner_gid   = 1654
      permissions = "750"
    }
  }
}

resource "aws_iam_role_policy" "task_efs" {
  count = var.sqlite_on_efs ? 1 : 0
  name  = "efs-client"
  role  = aws_iam_role.task.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = ["elasticfilesystem:ClientMount", "elasticfilesystem:ClientWrite"]
      Resource  = aws_efs_file_system.data[0].arn
      Condition = { StringEquals = { "elasticfilesystem:AccessPointArn" = aws_efs_access_point.data[0].arn } }
    }]
  })
}

# ---------------------------------------------------------------- ECS
resource "aws_cloudwatch_log_group" "api" {
  name              = "/ecs/${var.name}/api"
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
}

resource "aws_ecs_cluster" "this" {
  name = var.name
  setting {
    name  = "containerInsights"
    value = "enhanced"
  }
}

resource "aws_ecs_task_definition" "api" {
  family                   = "${var.name}-api"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.cpu
  memory                   = var.memory
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn
  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }
  container_definitions = jsonencode([{
    name         = local.container
    image        = var.image
    essential    = true
    portMappings = [{ containerPort = local.port, protocol = "tcp" }]
    environment  = [for k, v in merge(local.base_env, var.environment) : { name = k, value = v }]
    secrets      = var.connection_string_secret_arn == null ? [] : [{ name = "ConnectionStrings__Aegis", valueFrom = var.connection_string_secret_arn }]
    mountPoints  = var.sqlite_on_efs ? [{ sourceVolume = "data", containerPath = "/app/data", readOnly = false }] : []
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.api.name
        awslogs-region        = data.aws_region.current.region
        awslogs-stream-prefix = "api"
      }
    }
    linuxParameters = { initProcessEnabled = true } # needed by ECS Exec
  }])
  dynamic "volume" {
    for_each = var.sqlite_on_efs ? [1] : []
    content {
      name = "data"
      efs_volume_configuration {
        file_system_id     = aws_efs_file_system.data[0].id
        transit_encryption = "ENABLED"
        authorization_config {
          access_point_id = aws_efs_access_point.data[0].id
          iam             = "ENABLED"
        }
      }
    }
  }
}

resource "aws_ecs_service" "api" {
  name                   = "api"
  cluster                = aws_ecs_cluster.this.id
  task_definition        = aws_ecs_task_definition.api.arn
  desired_count          = local.desired
  launch_type            = "FARGATE"
  platform_version       = "LATEST"
  enable_execute_command = var.enable_execute_command
  propagate_tags         = "SERVICE"
  # one task at a time when SQLite is on EFS (never two writers), rolling otherwise
  deployment_minimum_healthy_percent = var.sqlite_on_efs ? 0 : 100
  deployment_maximum_percent         = var.sqlite_on_efs ? 100 : 200
  health_check_grace_period_seconds  = 60
  deployment_circuit_breaker {
    enable   = true
    rollback = true # a deployment whose tasks do not get healthy rolls back by itself
  }
  network_configuration {
    subnets          = var.app_subnet_ids
    security_groups  = [aws_security_group.task.id]
    assign_public_ip = false
  }
  load_balancer {
    target_group_arn = aws_lb_target_group.api.arn
    container_name   = local.container
    container_port   = local.port
  }
  lifecycle {
    # the app pipeline registers new task definition revisions; autoscaling changes the count
    ignore_changes = [task_definition, desired_count]
  }
  depends_on = [aws_lb_listener_rule.from_cloudfront, aws_efs_mount_target.data]
}

# ---------------------------------------------------------------- autoscaling
resource "aws_appautoscaling_target" "api" {
  count              = local.max > local.desired ? 1 : 0
  service_namespace  = "ecs"
  resource_id        = "service/${aws_ecs_cluster.this.name}/${aws_ecs_service.api.name}"
  scalable_dimension = "ecs:service:DesiredCount"
  min_capacity       = local.desired
  max_capacity       = local.max
}

resource "aws_appautoscaling_policy" "cpu" {
  count              = local.max > local.desired ? 1 : 0
  name               = "${var.name}-cpu"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = aws_appautoscaling_target.api[0].service_namespace
  resource_id        = aws_appautoscaling_target.api[0].resource_id
  scalable_dimension = aws_appautoscaling_target.api[0].scalable_dimension
  target_tracking_scaling_policy_configuration {
    target_value       = 60
    scale_in_cooldown  = 300
    scale_out_cooldown = 60
    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageCPUUtilization"
    }
  }
}
