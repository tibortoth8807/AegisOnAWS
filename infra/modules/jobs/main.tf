# Aegis has a background worker for its daily jobs (joiners start, leavers lose access, access expires). With two or
# more ECS tasks every task would run them, so in AWS they run once: EventBridge Scheduler -> Lambda -> the API.
# API Gateway adds an on-demand trigger for operators, IAM-authorised.

data "archive_file" "code" {
  type        = "zip"
  source_dir  = var.source_dir
  output_path = "${path.module}/.build/${var.name}-daily-jobs.zip"
  excludes    = ["test", "node_modules", "package-lock.json"]
}

data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda" {
  name               = "${var.name}-daily-jobs"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${var.name}-daily-jobs"
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
}

resource "aws_iam_role_policy" "lambda_logs" {
  name = "logs"
  role = aws_iam_role.lambda.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = "${aws_cloudwatch_log_group.lambda.arn}:*"
    }]
  })
}

resource "aws_lambda_function" "daily_jobs" {
  function_name    = "${var.name}-daily-jobs"
  role             = aws_iam_role.lambda.arn
  runtime          = "nodejs22.x"
  architectures    = ["arm64"] # Graviton: about 20 % cheaper per GB-second
  handler          = "index.handler"
  filename         = data.archive_file.code.output_path
  source_code_hash = data.archive_file.code.output_base64sha256
  timeout          = 60
  memory_size      = 256
  environment {
    variables = {
      API_BASE_URL = var.api_base_url
      ADMIN_USER   = var.admin_user
    }
  }
  logging_config {
    log_format = "JSON"
    log_group  = aws_cloudwatch_log_group.lambda.name
  }
  tracing_config {
    mode = "Active" # X-Ray traces of the call to the API
  }
}

resource "aws_iam_role_policy_attachment" "xray" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/AWSXRayDaemonWriteAccess"
}

# ---------------------------------------------------------------- schedule
resource "aws_sqs_queue" "dlq" {
  count                     = var.enable_schedule ? 1 : 0
  name                      = "${var.name}-daily-jobs-dlq"
  message_retention_seconds = 1209600 # 14 days to look at a failed run
  sqs_managed_sse_enabled   = true
}

data "aws_iam_policy_document" "scheduler_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["scheduler.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "scheduler" {
  count              = var.enable_schedule ? 1 : 0
  name               = "${var.name}-daily-jobs-scheduler"
  assume_role_policy = data.aws_iam_policy_document.scheduler_assume.json
}

resource "aws_iam_role_policy" "scheduler" {
  count = var.enable_schedule ? 1 : 0
  name  = "invoke-and-dead-letter"
  role  = aws_iam_role.scheduler[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["lambda:InvokeFunction"], Resource = [aws_lambda_function.daily_jobs.arn] },
      { Effect = "Allow", Action = ["sqs:SendMessage"], Resource = [aws_sqs_queue.dlq[0].arn] },
    ]
  })
}

resource "aws_scheduler_schedule" "daily" {
  count                        = var.enable_schedule ? 1 : 0
  name                         = "${var.name}-daily-jobs"
  schedule_expression          = var.schedule_expression
  schedule_expression_timezone = var.schedule_timezone
  flexible_time_window {
    mode = "OFF"
  }
  target {
    arn      = aws_lambda_function.daily_jobs.arn
    role_arn = aws_iam_role.scheduler[0].arn
    retry_policy {
      maximum_retry_attempts       = 3
      maximum_event_age_in_seconds = 3600
    }
    dead_letter_config {
      arn = aws_sqs_queue.dlq[0].arn
    }
  }
}

# ---------------------------------------------------------------- on-demand API
resource "aws_apigatewayv2_api" "jobs" {
  count         = var.enable_api ? 1 : 0
  name          = "${var.name}-jobs"
  protocol_type = "HTTP"
  description   = "Run the Aegis daily jobs on demand (IAM authorisation: sign the request with SigV4)"
}

resource "aws_apigatewayv2_integration" "jobs" {
  count                  = var.enable_api ? 1 : 0
  api_id                 = aws_apigatewayv2_api.jobs[0].id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.daily_jobs.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "run" {
  count              = var.enable_api ? 1 : 0
  api_id             = aws_apigatewayv2_api.jobs[0].id
  route_key          = "POST /jobs/daily"
  target             = "integrations/${aws_apigatewayv2_integration.jobs[0].id}"
  authorization_type = "AWS_IAM" # only principals with execute-api:Invoke on this route
}

resource "aws_cloudwatch_log_group" "api" {
  count             = var.enable_api ? 1 : 0
  name              = "/aws/apigateway/${var.name}-jobs"
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
}

resource "aws_apigatewayv2_stage" "default" {
  count       = var.enable_api ? 1 : 0
  api_id      = aws_apigatewayv2_api.jobs[0].id
  name        = "$default"
  auto_deploy = true
  default_route_settings {
    throttling_burst_limit = 2
    throttling_rate_limit  = 1
  }
  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.api[0].arn
    format = jsonencode({
      requestId = "$context.requestId", caller = "$context.identity.userArn", route = "$context.routeKey",
      status    = "$context.status", latency = "$context.integrationLatency"
    })
  }
}

resource "aws_lambda_permission" "api" {
  count         = var.enable_api ? 1 : 0
  statement_id  = "AllowApiGateway"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.daily_jobs.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.jobs[0].execution_arn}/*/*/jobs/daily"
}

# ---------------------------------------------------------------- alarms
resource "aws_cloudwatch_metric_alarm" "errors" {
  count               = var.alert_topic_arn == null ? 0 : 1
  alarm_name          = "${var.name}-daily-jobs-failed"
  alarm_description   = "The daily jobs Lambda failed (the API answered an error or was unreachable)."
  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  dimensions          = { FunctionName = aws_lambda_function.daily_jobs.function_name }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [var.alert_topic_arn]
}

resource "aws_cloudwatch_metric_alarm" "dlq" {
  count               = var.alert_topic_arn != null && var.enable_schedule ? 1 : 0
  alarm_name          = "${var.name}-daily-jobs-dead-letters"
  alarm_description   = "A scheduled run gave up after its retries and went to the dead-letter queue."
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateNumberOfMessagesVisible"
  dimensions          = { QueueName = aws_sqs_queue.dlq[0].name }
  statistic           = "Maximum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [var.alert_topic_arn]
}
