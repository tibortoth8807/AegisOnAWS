# Aegis on AWS

**[Aegis](https://github.com/tibortoth8807/Aegis) – an employee & access portal (.NET 10 API, React UI) – moved to AWS, all in Terraform.** A landing-zone-sized setup for one workload: network tiers, encryption with customer managed keys, ECS Fargate behind CloudFront, RDS for SQL Server, a scheduled Lambda, monitoring and alerting, threat detection, CI/CD with OIDC – plus the migration plan, a Well-Architected review and the costs.

[![Infrastructure](https://github.com/tibortoth8807/AegisOnAWS/actions/workflows/infrastructure.yml/badge.svg)](https://github.com/tibortoth8807/AegisOnAWS/actions/workflows/infrastructure.yml)

| | |
|---|---|
| **IaC** | Terraform modules + Terragrunt (dev, prod, global, LocalStack, EKS sandbox), S3 state with native locking and KMS |
| **Network** | VPC with public / app / data tiers in 2 AZs, NAT per environment strategy, S3 gateway + interface endpoints, flow logs |
| **Compute** | ECS Fargate behind an ALB, autoscaling, circuit-breaker rollbacks; optional EKS |
| **Data** | RDS for SQL Server (encrypted, backups, TLS only), EFS for the cheapest dev, S3 |
| **Edge** | CloudFront for the React build and the API (one domain), security headers, origin locked to CloudFront |
| **Serverless** | EventBridge Scheduler → Lambda (daily jobs), API Gateway with IAM auth, SQS dead-letter queue |
| **Security** | IAM least privilege, KMS, Secrets Manager, GuardDuty, account guard rails, checkov in CI |
| **Operations** | CloudWatch dashboard and alarms → SNS, budgets |
| **CI/CD** | GitHub Actions with OIDC (no keys): fmt, validate, tflint, checkov, plan on PRs, gated applies, app deployment |

## Architecture

```mermaid
flowchart LR
  user((User)) -->|HTTPS| cf[CloudFront<br/>security headers]
  cf -->|/*| s3[(S3<br/>React build)]
  cf -->|/api/* + X-Origin-Verify| alb[ALB<br/>public subnets<br/>CloudFront prefix list only]
  subgraph vpc[VPC 10.x.0.0/16 – 2 AZs]
    alb --> ecs[ECS Fargate<br/>Aegis API<br/>app subnets]
    ecs --> rds[(RDS SQL Server<br/>data subnets)]
    ecs -.dev.-> efs[(EFS<br/>SQLite)]
    ecs --> nat[NAT] --> ldap[LDAP / mail]
  end
  sched[EventBridge Scheduler<br/>daily 03:00] --> lambda[Lambda<br/>daily jobs] -->|POST /api/jobs/daily| cf
  apigw[API Gateway<br/>IAM auth] --> lambda
  sched -.failed.-> dlq[(SQS DLQ)]
  ecs -. secrets .-> sm[Secrets Manager]
  kms[KMS CMK] -. encrypts .- rds & efs & sm & logs[CloudWatch Logs]
  alarms[CloudWatch alarms] & gd[GuardDuty] & budget[Budgets] --> sns[SNS] --> mail((Mail))
```

Request path: the browser only talks to CloudFront. Static files come from a private S3 bucket (Origin Access Control); `/api/*` goes to the load balancer, which accepts CloudFront's addresses only and forwards a request only when it carries the secret origin header. The tasks run in private subnets; the database sits in subnets without any route out.

## Repository

```text
infra/
  bootstrap/            state bucket + KMS key (run once, local state)
  modules/              plain Terraform modules, no environment knowledge
    network/            VPC, three subnet tiers, NAT strategy, endpoints, flow logs
    security/           KMS key, alert topic, GuardDuty, budget, account guard rails
    ecr/                image repository (immutable tags, scan on push)
    database/           RDS for SQL Server, connection string in Secrets Manager
    service/            ECS cluster, task, service, ALB, autoscaling, optional EFS
    frontend/           S3 + CloudFront (OAC, two origins, security headers)
    jobs/               Lambda, EventBridge Scheduler, API Gateway, DLQ, alarms
    monitoring/         CloudWatch alarms and dashboard
    github-oidc/        GitHub OIDC provider, plan and apply roles
    deploy-role/        least-privilege deploy role per environment
    eks/                optional cluster (access entries, KMS for secrets, spot nodes)
  live/                 Terragrunt: one unit per component and environment
    root.hcl            backend, provider, default tags
    account.hcl         account id, region, state bucket
    global/  dev/  prod/  local/  sandbox-eks/
lambda/daily-jobs/      the Lambda (Node 22, no dependencies) + tests
localstack/             LocalStack for the serverless part, on your machine
docs/                   decisions, Well-Architected review, migration plan, costs
.github/workflows/      infrastructure pipeline, application deployment
```

## Environments

| | dev | prod |
|---|---|---|
| NAT | one gateway | one per AZ |
| Interface endpoints | – | ECR, logs, Secrets Manager, STS |
| Database | SQLite on encrypted EFS (one task) | RDS for SQL Server, 14-day backups, deletion protection |
| Tasks | 1 × 0.5 vCPU / 1 GB, ECS Exec | 2–4 × 1 vCPU / 2 GB, autoscaling |
| Logs kept | 14 days | 90 days |
| Cost | ~90 USD/month, ~0.13 USD/hour as a session | ~330 USD/month |

Environments differ only in `env.hcl` and unit inputs; the modules are the same. Details and levers in [docs/costs.md](docs/costs.md).

## The interesting parts

- **No keys anywhere.** GitHub Actions exchange their OIDC token for 1-hour AWS credentials. The plan role is read-only and trusts pull requests; the apply role only trusts the `dev`/`prod` GitHub environments (prod with required reviewers); each environment's deploy role may push one image repository, roll one service, pass its two task roles, write one bucket and invalidate one distribution – [deploy-role](infra/modules/deploy-role/main.tf).
- **The ALB cannot be reached around CloudFront** – managed prefix list in the security group and a secret header rule on the listener ([service](infra/modules/service/main.tf)).
- **The data tier has no route out**, and its security group rule is created by the service (it owns the task security group) – no dependency cycle between the two stacks.
- **The daily jobs moved out of the containers**: with several tasks, every task would run them. EventBridge Scheduler (time zone, retries, dead-letter queue) → Lambda → the API. Operators trigger them on demand through API Gateway with IAM (SigV4) auth.
- **Customer managed KMS key per environment**: the key policy decides who may decrypt logs, the database, EFS, secrets and the alert topic.
- **One image, promoted**: ECR with immutable tags lives in `global`; prod deploys a tag that ran in dev instead of rebuilding.
- **Rollback is built in**: the ECS deployment circuit breaker rolls back a release whose tasks do not get healthy; S3 versioning restores the previous frontend.

The reasoning and trade-offs are in [docs/decisions.md](docs/decisions.md); a review against the six pillars, gaps included, in [docs/well-architected.md](docs/well-architected.md); how the move from Docker Compose would be run, in [docs/migration.md](docs/migration.md).

## Try it

### Without an AWS account

```bash
make check                  # fmt, validate, tflint, checkov, Lambda tests – what CI runs
make local-up local-apply   # LocalStack: KMS, SNS, VPC, the Lambda with its schedule and DLQ
make local-invoke           # runs the daily jobs Lambda against Aegis on localhost:8080
```

LocalStack Community emulates the serverless and networking parts; ECS, RDS, CloudFront and HTTP APIs are Pro features, so `live/local` leaves them out.

### In your own AWS account

Needs Terraform ≥ 1.10, Terragrunt, the AWS CLI with an administrator profile, Docker.

1. **Budget first**: in Billing, create a budget alert. Then `cd infra/bootstrap && terraform init && terraform apply -var name=aegis-tfstate-<account-id>`.
2. Fill in `infra/live/account.hcl` (account id, state bucket and key, your e-mail).
3. `cd infra/live/global && terragrunt run --all apply` – ECR and the GitHub roles.
4. Push a first image: in the Aegis repository `docker build -f src/Aegis.Api/Dockerfile -t <ecr-url>:initial . && docker push <ecr-url>:initial`.
5. `make apply ENV=dev` – about 15 minutes (CloudFront is the slow one). Confirm the SNS subscription mail.
6. Open the `frontend` output URL. Then deploy through GitHub: set the repository variables `AWS_PLAN_ROLE`, `AWS_APPLY_ROLE` and per environment `AWS_DEPLOY_ROLE`, `ECS_CLUSTER`, `FRONTEND_BUCKET`, `DISTRIBUTION_ID` from the outputs, and run **Deploy Aegis**.
7. **`make destroy ENV=dev`** when you are done.

## CI/CD

```mermaid
flowchart LR
  pr[Pull request] --> s[fmt · validate · tflint · checkov · Lambda tests] --> p[plan dev<br/>OIDC: github-plan]
  main[Merge to main] --> s2[static checks] --> p2[plan] --> a[apply dev<br/>OIDC: github-apply]
  manual[Run workflow: prod] --> p3[plan prod] --> review{{required reviewers}} --> a3[apply prod]
  app[Deploy Aegis] --> b[build image → ECR] --> t[new task definition → ECS<br/>waits for stability, rollback on failure] --> f[React build → S3 → invalidate]
```

The plan and apply jobs are skipped until `AWS_PLAN_ROLE` is set, so the static checks run on a fork without any AWS account.

## What a real landing zone adds

This is one account with environments side by side. For a customer it would be AWS Organizations / Control Tower with separate accounts – management, security tooling (GuardDuty and Security Hub delegated administrator), log archive (organisation CloudTrail), shared services (ECR, networking) and one account per workload environment – with service control policies as guard rails. The modules stay the same; the provider assumes a role per account. See [ADR 8](docs/decisions.md#8-one-account-here-an-account-per-environment-in-real-life).

## Status

Built as a learning and portfolio project. The modules are validated statically in CI (`terraform validate`, tflint, checkov) and the serverless part runs in LocalStack; applying to a real account costs money – see the costs before you do, and destroy afterwards.

## License

[MIT](LICENSE)
