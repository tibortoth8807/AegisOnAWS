output "function_name" {
  value = aws_lambda_function.daily_jobs.function_name
}

output "api_endpoint" {
  description = "POST {api_endpoint}/jobs/daily, signed with SigV4 (e.g. awscurl --service execute-api)."
  value       = try(aws_apigatewayv2_api.jobs[0].api_endpoint, null)
}

output "dead_letter_queue_url" {
  value = try(aws_sqs_queue.dlq[0].url, null)
}
