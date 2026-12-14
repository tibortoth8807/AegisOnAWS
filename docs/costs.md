# What it costs

Approximate on-demand prices in **eu-central-1 (Frankfurt)**, USD, rounded – for the design discussion, not a quote.
Check the [AWS Pricing Calculator](https://calculator.aws/) before applying; prices change.

## dev (always on)

| Item | Sizing | ~ per month |
|---|---|---|
| NAT gateway | 1 × (0.052/h) + little data | 38 |
| Application Load Balancer | 1, minimal traffic | 22 |
| Fargate | 1 task, 0.5 vCPU / 1 GB | 21 |
| EFS (SQLite) | < 1 GB | 0.5 |
| CloudFront, S3 | inside the always-free tier | 0 |
| Lambda, Scheduler, API Gateway, SQS | one run a day | 0 |
| KMS key, Secrets Manager | 1 + 0 | 1 |
| CloudWatch | logs, 8 alarms, 1 dashboard, Container Insights | 5 |
| GuardDuty | small account (30 days free) | 3 |
| **Total** | | **~ 90** |

**As a session:** about **0.13 USD per hour** – apply, explore, `make destroy ENV=dev`. A three-hour session costs less than a coffee. Set the budget alert (`monthly_budget_usd`) anyway.

## prod (as configured)

| Item | Sizing | ~ per month |
|---|---|---|
| NAT gateways | 2 | 76 |
| Interface endpoints | 5 services × 2 AZ | 88 |
| Application Load Balancer | | 25 |
| Fargate | 2 tasks, 1 vCPU / 2 GB (scales to 4) | 83 |
| RDS SQL Server Express | db.t3.small, 20 GB gp3, 14-day backups | 40 |
| CloudWatch, GuardDuty, KMS, Secrets Manager | | 15 |
| **Total** | | **~ 330** |

## Where the money goes – and the levers

- **NAT and interface endpoints are a third of prod.** Levers: IPv6 with an egress-only gateway for outbound traffic, fewer endpoints (ECR + S3 gateway cover most), or one shared-services VPC with endpoints for many workloads (Transit Gateway).
- **SQL Server licensing.** Standard Edition Multi-AZ would add over 1,000 USD/month. Porting to PostgreSQL (Aurora or RDS) removes the licence – see [decisions](decisions.md), ADR 4.
- **Fargate.** Savings Plans (compute, 1 year) cut ~20-50 %; ARM64 (Graviton) is ~20 % cheaper once the image is built for arm64; Fargate Spot for dev.
- **EKS sandbox.** Control plane 0.10 USD/hour plus two spot t3.medium nodes ≈ 0.13 USD/hour together – sessions only.
