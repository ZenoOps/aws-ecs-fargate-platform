# Container Platform on AWS ECS Fargate

A multi-AZ web platform on AWS with blue-green releases, private networking and self-hosted observability. It is built with Terraform and released through GitHub Actions.

![Architecture diagram](aws-ecs-platform/architecture.png)

*Names, domains and identifiers have been generalised.*

## Overview

The platform runs a web frontend, a backend API, background workers and two private services on one ECS Fargate cluster across two Availability Zones. PostgreSQL holds application data. Valkey handles queues, sessions and locks. A separate, peered VPC hosts the monitoring stack.

| Area | Technology |
|---|---|
| Compute | ECS Fargate, Service Auto Scaling, Lambda, EC2 |
| Networking | VPC, Application Load Balancer, Service Connect, VPC endpoints, NAT gateways, Route 53 |
| Data | RDS PostgreSQL Multi-AZ, Valkey, EFS, S3 |
| Security | Cognito, Secrets Manager, Certificate Manager, private subnets |
| Observability | OpenTelemetry, SigNoz, ClickHouse, Fluent Bit, CloudWatch, SNS |
| Delivery | Terraform, GitHub Actions, ECR |

## How it works

**Requests.** Route 53 points to a public load balancer that terminates TLS. API paths go to the backend and everything else goes to the frontend. Users sign in with Amazon Cognito over OIDC. The backend and workers call the private services through ECS Service Connect.

**Releases.** GitHub Actions builds the backend and frontend images for each commit and rebuilds the supporting images only when their inputs change. Task definitions pin every image by digest. One-off tasks run the database migrations before the services roll out. The frontend and backend use blue-green deployments: a Lambda function checks every new task before traffic switches, and the old version stays up for 15 more minutes in case a rollback is needed. The other services use rolling deployments.

**Scaling.** The frontend, backend, workers and private services scale on CPU and memory targets. The backend, workers and gateway also have a faster policy that adds tasks after one minute of very high CPU. For the target policies, scale-out cooldown is 60 seconds and scale-in is 600 seconds, so capacity arrives quickly and leaves slowly.

**Monitoring.** Services send telemetry over VPC peering to an OpenTelemetry Collector. SigNoz provides 13 dashboards and 9 log alert rules that notify Slack. CloudWatch alarms cover the AWS resources and send email through SNS, so alerting does not depend on SigNoz alone.

## Design decisions

| Decision | Reason | Trade-off |
|---|---|---|
| Blue-green for the frontend and backend | A bad version can be caught before it takes traffic | Extra tasks run during each release |
| VPC endpoints for AWS services | Image pulls, logs and secrets stay on private routes | Interface endpoints have an hourly cost |
| One NAT gateway per AZ | Losing one zone does not cut outbound access for the other | Higher cost than a shared gateway |
| Valkey as a single task with its log on EFS | Simple to run, and data survives a task restart | Brief interruption while the task recovers |
| Monitoring in its own VPC | Heavy telemetry load does not compete with the application | A separate host to patch and back up |

## Files

- [`architecture.png`](aws-ecs-platform/architecture.png): the diagram as an image
- [`architecture.drawio`](aws-ecs-platform/architecture.drawio): editable source, opens in [diagrams.net](https://app.diagrams.net)
- [`infra/`](aws-ecs-platform/infra/README.md): Terraform, container files and release scripts
- [`.github/workflows/`](aws-ecs-platform/.github/workflows): Terraform, SigNoz provisioning and ECS release workflows
