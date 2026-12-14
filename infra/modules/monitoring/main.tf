data "aws_region" "current" {}

locals {
  region = data.aws_region.current.region
  alarm_defs = merge({
    "alb-5xx" = {
      description = "The API answers 5xx (more than 5 in 5 minutes)."
      namespace   = "AWS/ApplicationELB", metric = "HTTPCode_Target_5XX_Count", statistic = "Sum", threshold = 5
      dimensions  = { LoadBalancer = var.alb_arn_suffix }
    }
    "unhealthy-tasks" = {
      description = "A task fails the load balancer health check."
      namespace   = "AWS/ApplicationELB", metric = "UnHealthyHostCount", statistic = "Maximum", threshold = 0
      dimensions  = { LoadBalancer = var.alb_arn_suffix, TargetGroup = var.target_group_arn_suffix }
    }
    "slow-responses" = {
      description = "p95 response time above 1 second."
      namespace   = "AWS/ApplicationELB", metric = "TargetResponseTime", statistic = null, extended = "p95", threshold = 1
      dimensions  = { LoadBalancer = var.alb_arn_suffix }
    }
    "ecs-cpu" = {
      description = "The tasks use more than 80 % CPU (autoscaling should have reacted)."
      namespace   = "AWS/ECS", metric = "CPUUtilization", statistic = "Average", threshold = 80
      dimensions  = { ClusterName = var.cluster_name, ServiceName = var.service_name }
    }
    "ecs-memory" = {
      description = "The tasks use more than 85 % of their memory."
      namespace   = "AWS/ECS", metric = "MemoryUtilization", statistic = "Average", threshold = 85
      dimensions  = { ClusterName = var.cluster_name, ServiceName = var.service_name }
    }
    "api-errors" = {
      description = "Error lines in the API log (fail or crit)."
      namespace   = "Aegis/${var.name}", metric = "ApiErrorLogs", statistic = "Sum", threshold = 0
      dimensions  = {}
    }
    }, var.db_instance_id == null ? {} : {
    "db-cpu" = {
      description = "Database CPU above 80 %."
      namespace   = "AWS/RDS", metric = "CPUUtilization", statistic = "Average", threshold = 80
      dimensions  = { DBInstanceIdentifier = var.db_instance_id }
    }
    "db-storage" = {
      description = "Less than 2 GB free storage on the database (autoscaling has a ceiling)."
      namespace   = "AWS/RDS", metric = "FreeStorageSpace", statistic = "Minimum", threshold = 2147483648, comparison = "LessThanThreshold"
      dimensions  = { DBInstanceIdentifier = var.db_instance_id }
    }
  })
  # the definitions differ in shape; for_each needs one element type
  alarms = {
    for k, v in local.alarm_defs : k => {
      description = v.description
      namespace   = v.namespace
      metric      = v.metric
      statistic   = try(v.statistic, null)
      extended    = try(v.extended, null)
      threshold   = v.threshold
      comparison  = try(v.comparison, "GreaterThanThreshold")
      dimensions  = tomap(v.dimensions)
    }
  }
}

# ASP.NET Core console logs: "fail:" / "crit:" at the start of a line
resource "aws_cloudwatch_log_metric_filter" "api_errors" {
  name           = "${var.name}-api-errors"
  log_group_name = var.log_group_name
  pattern        = "?\"fail:\" ?\"crit:\""
  metric_transformation {
    name          = "ApiErrorLogs"
    namespace     = "Aegis/${var.name}"
    value         = "1"
    default_value = "0"
  }
}

resource "aws_cloudwatch_metric_alarm" "this" {
  for_each            = local.alarms
  alarm_name          = "${var.name}-${each.key}"
  alarm_description   = each.value.description
  namespace           = each.value.namespace
  metric_name         = each.value.metric
  dimensions          = each.value.dimensions
  statistic           = each.value.statistic
  extended_statistic  = each.value.extended
  period              = 300
  evaluation_periods  = 1
  threshold           = each.value.threshold
  comparison_operator = each.value.comparison
  treat_missing_data  = "notBreaching"
  alarm_actions       = [var.alert_topic_arn]
  ok_actions          = [var.alert_topic_arn]
}

resource "aws_cloudwatch_dashboard" "this" {
  dashboard_name = var.name
  dashboard_body = jsonencode({
    widgets = concat([
      {
        type       = "text", x = 0, y = 0, width = 24, height = 2
        properties = { markdown = "## ${var.name}\nCloudFront → ALB → ECS Fargate${var.db_instance_id == null ? " (SQLite on EFS)" : " → RDS SQL Server"} · daily jobs: EventBridge Scheduler → Lambda" }
      },
      {
        type = "metric", x = 0, y = 2, width = 8, height = 6
        properties = {
          title = "Requests and errors (ALB)", region = local.region, stat = "Sum", period = 60
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", var.alb_arn_suffix],
            [".", "HTTPCode_Target_4XX_Count", ".", "."],
            [".", "HTTPCode_Target_5XX_Count", ".", "."],
          ]
        }
      },
      {
        type = "metric", x = 8, y = 2, width = 8, height = 6
        properties = {
          title = "Response time (ALB)", region = local.region, period = 60
          metrics = [
            ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", var.alb_arn_suffix, { stat = "p50" }],
            ["...", { stat = "p95" }],
          ]
        }
      },
      {
        type = "metric", x = 16, y = 2, width = 8, height = 6
        properties = {
          title = "CloudFront", region = "us-east-1", stat = "Sum", period = 300
          metrics = [
            ["AWS/CloudFront", "Requests", "DistributionId", var.distribution_id, "Region", "Global"],
            [".", "5xxErrorRate", ".", ".", ".", ".", { stat = "Average", yAxis = "right" }],
          ]
        }
      },
      {
        type = "metric", x = 0, y = 8, width = 12, height = 6
        properties = {
          title = "ECS service", region = local.region, stat = "Average", period = 60
          metrics = [
            ["AWS/ECS", "CPUUtilization", "ClusterName", var.cluster_name, "ServiceName", var.service_name],
            [".", "MemoryUtilization", ".", ".", ".", "."],
          ]
        }
      },
      {
        type = "metric", x = 12, y = 8, width = 12, height = 6
        properties = {
          title   = "Running tasks", region = local.region, stat = "Average", period = 60
          metrics = [["ECS/ContainerInsights", "RunningTaskCount", "ClusterName", var.cluster_name, "ServiceName", var.service_name]]
        }
      },
      ], var.db_instance_id == null ? [] : [{
        type = "metric", x = 0, y = 14, width = 12, height = 6
        properties = {
          title = "Database", region = local.region, stat = "Average", period = 300
          metrics = [
            ["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", var.db_instance_id],
            [".", "DatabaseConnections", ".", ".", { yAxis = "right" }],
          ]
        }
      }], var.lambda_function_name == null ? [] : [{
        type = "metric", x = 12, y = 14, width = 12, height = 6
        properties = {
          title = "Daily jobs (Lambda)", region = local.region, stat = "Sum", period = 3600
          metrics = [
            ["AWS/Lambda", "Invocations", "FunctionName", var.lambda_function_name],
            [".", "Errors", ".", "."],
          ]
        }
    }])
  })
}
