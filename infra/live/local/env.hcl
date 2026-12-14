# local: LocalStack (docker compose -f localstack/docker-compose.yml up). Only what LocalStack Community emulates:
# VPC, KMS, SNS, Lambda, EventBridge Scheduler, SQS, CloudWatch. No ECS/RDS/CloudFront (Pro features).
locals {
  environment = "local"
  localstack  = true
}
