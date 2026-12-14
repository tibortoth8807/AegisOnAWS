# Migrating Aegis to AWS

How Aegis gets from "Docker Compose on a server" to this architecture – the plan a customer would get.

## Starting point

- One VM: Docker Compose with the API, SQL Server and the React build served by a web server.
- Daily jobs inside the API process. Logs in files. Backups: a nightly SQL dump to a share.

## Target

CloudFront → ALB → ECS Fargate → RDS for SQL Server, the React build on S3, daily jobs in a scheduled Lambda, everything in Terraform – see the README diagram.

## What changes in the application

Almost nothing, on purpose (re-platform, not re-architect):

| Change | Why |
|---|---|
| `Jobs__Enabled=false`, jobs called by the Lambda | Several tasks must not run the jobs several times |
| `ASPNETCORE_FORWARDEDHEADERS_ENABLED=true` | Correct scheme and client IP behind CloudFront and the ALB |
| Connection string from Secrets Manager | No secrets in configuration files |
| Frontend built with `VITE_API_URL=/` | Same origin through CloudFront |
| Logs to stdout (already) | The awslogs driver ships them to CloudWatch |

## Phases

1. **Foundation** (1–2 days) – bootstrap the state bucket, `global` (ECR, GitHub OIDC), `dev` environment. Deploy the current version to dev and run the smoke tests.
2. **Data rehearsal** – restore last night's backup into RDS (native backup/restore through S3: `rds_restore_database`), point dev at it, compare row counts and run the application's integration tests against it. Measure how long the restore takes: that is the downtime of the cut-over.
3. **Production environment** – `prod` applied, empty. Load test against it (API scenarios from the Aegis repository's performance tests).
4. **Cut-over** (planned window, about the restore time + 30 minutes):
   1. Announce, lower the DNS TTL to 60 s a day before.
   2. Put the old system in read-only mode / stop it.
   3. Final backup → S3 → restore into RDS.
   4. Deploy the release that is running today (same version – no feature changes during a migration).
   5. Smoke tests through CloudFront: sign-in, a request through approval, an export.
   6. Switch DNS (Route 53 alias to CloudFront).
5. **Hypercare** – watch the dashboard and alarms for a week; keep the old VM stopped but intact.
6. **Decommission** – after a successful month-end: final backup of the old system to S3 Glacier, shut the VM down.

## Rollback

Until DNS is switched: nothing to roll back. After the switch, within the window: DNS back to the old system (it was only stopped). After users created new data in AWS: export the new rows (EF Core migrations make the schema identical) or roll forward – decided in advance, written into the cut-over plan.

## For larger migrations

- **AWS DMS** with continuous replication keeps downtime to minutes instead of the restore time.
- **AWS Application Migration Service (MGN)** for servers that are lifted as they are.
- **Migration Hub / Migration Evaluator** to inventory and size dozens of applications first.
