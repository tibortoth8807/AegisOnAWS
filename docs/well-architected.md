# Well-Architected review

A review of this design against the six pillars of the [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) – what is in place, and the gaps, honestly. The gaps are the backlog.

## Operational excellence

| In place | Gap / next step |
|---|---|
| Everything is code (Terraform + Terragrunt); plans on every pull request, applies only through the pipeline | Drift detection: a scheduled `plan` that alerts on changes made outside Terraform |
| Deployments are automated and reversible: ECS circuit breaker rolls back, S3 versioning restores the previous frontend | Blue/green or canary deployments (CodeDeploy) for the API |
| CloudWatch dashboard per environment; alarms on 5xx, latency, unhealthy tasks, CPU, memory, error logs, database, failed jobs | Runbooks linked from the alarm descriptions |
| ECS Exec in dev for debugging, audited | Centralised logs (log archive account), structured logging in the API |

## Security

| In place | Gap / next step |
|---|---|
| No long-lived credentials: GitHub Actions use OIDC; three roles, least privilege for deployments | Permissions boundary and SCPs around the apply role |
| Network tiers: nothing public except the ALB, which only accepts CloudFront (prefix list + secret header); the data tier has no route out | AWS WAF on CloudFront (managed rule sets, rate limiting) – left out for cost |
| Encryption at rest with a customer managed KMS key per environment (logs, RDS, EFS, secrets, SNS); TLS in transit (CloudFront, `rds.force_ssl`, EFS transit encryption) | HTTPS between CloudFront and the ALB by default (needs a domain and an ACM certificate) |
| Secrets in Secrets Manager, injected by ECS; nothing secret in environment variables or images | Automatic rotation of the database password (ADR 3) |
| GuardDuty with high-severity findings to the alert topic; VPC flow logs; S3 public access blocked account-wide; EBS encryption by default | Security Hub with the AWS Foundational Security Best Practices standard; organisation CloudTrail |
| Static analysis in CI (checkov, tflint); ECR scan on push; immutable image tags | Inspector for continuous image scanning; signed images |
| CloudFront security headers (HSTS, CSP, frame options) | Real sign-in instead of the demo header (Cognito or Entra ID, OIDC) |

## Reliability

| In place | Gap / next step |
|---|---|
| Two availability zones for subnets, ALB, tasks; prod: NAT per AZ | Multi-AZ database (Standard Edition or Aurora, ADR 4) |
| Health checks, rolling deployments with rollback, autoscaling on CPU (prod 2–4 tasks) | Load test to confirm the scaling thresholds |
| RDS automated backups (14 days), deletion protection, final snapshot; S3 versioning | Restore drill: a documented, tested restore into a new environment; AWS Backup plans with vault lock |
| Daily jobs with scheduler retries and a dead-letter queue with an alarm | Cross-region disaster recovery (pilot light) if the business needs it |

## Performance efficiency

| In place | Gap / next step |
|---|---|
| CloudFront in front of everything (static assets cached at the edge with immutable cache headers, HTTP/3) | Cache API responses that allow it (reference data) |
| Fargate sized per environment; target-tracking autoscaling | Graviton (ARM64) image for the API |
| Lambda on ARM64 | |

## Cost optimisation

| In place | Gap / next step |
|---|---|
| dev runs SQLite on EFS instead of RDS, one task, one NAT; designed to be destroyed after a session | Scheduled stop of dev outside working hours |
| Budget per environment with forecast and actual alerts | Cost allocation tags activated in Billing; Savings Plans for prod |
| S3 gateway endpoint (free) keeps image pulls off the NAT | Fewer interface endpoints or a shared-services VPC (see [costs](costs.md)) |
| ECR lifecycle policy, log retention, S3 noncurrent-version expiry | |

## Sustainability

| In place | Gap / next step |
|---|---|
| Serverless where load is spiky (Lambda for the daily jobs), right-sized tasks, autoscaling in rather than over-provisioning | ARM64 everywhere; dev switched off when unused |
