# Infrastructure code

Terraform, container files and release scripts for the platform in the [architecture diagram](../architecture.png). Names, domains and identifiers are placeholders.

## Two Terraform stages

| Stage | Folder | Creates |
|---|---|---|
| Bootstrap | `infra/bootstrap/` | VPCs, peering, NAT gateways, VPC endpoints, ECR, S3, RDS, Cognito, the TLS certificate and the SigNoz host |
| Final | `infra/` | Application load balancer, DNS, ECS cluster and services, Valkey storage, scaling policies, alarms and dashboard |

The final stage reads the bootstrap outputs from S3 state. Terraform creates task definitions as templates only. The release workflow registers the real revisions, with every image pinned by digest.

## Deployment order

1. **Terraform, bootstrap:** run the `terraform.yml` workflow with `plan`, review it, then `apply`. Apply uses exactly the plan that was reviewed.
2. **Secrets:** fill in the application secret (`scripts/build_application_secret.py` builds the JSON from an env file) and the Slack webhook secret.
3. **Terraform, final:** plan and apply the same way.
4. **SigNoz:** run `signoz-provisioning.yml` to create the admin login, Slack channel, alert rules and dashboards.
5. **Release:** run `ecs-release.yml` for every application release.

The workflows sign in to AWS through GitHub OIDC. They expect a GitHub Environment named `platform-test` with the secrets `AWS_ACCOUNT_ID`, `AWS_ROLE_ARN`, `TF_STATE_BUCKET` and `TF_PLAN_PASSPHRASE`.

The setting names in `terraform.tfvars` are examples. Each one must exist as a key in the application secret, and `PUBLIC_API_URL` is required because the frontend container reads it by name.

## Folders

| Folder | Contents |
|---|---|
| `vpc`, `edge`, `certificate` | Networking, load balancer, DNS and TLS |
| `ecs`, `ecr`, `lambda` | Services, scaling, blue-green releases, images and the release health check |
| `rds`, `s3`, `cognito` | Database, file storage and sign-in |
| `signoz`, `assets/signoz`, `templates` | Monitoring host, its configuration and first-boot script |
| `alarms` | CloudWatch alarms and dashboard |
| `docker` | Image definitions and container entrypoints |
| `scripts` | Release, provisioning and input checks |

In the diagram, the *gateway service* is LiteLLM (`litellm`) and the *internal service* is Collabora (`collabora`), which converts documents.

## What is not included

- The application source. The release workflow expects it in `backend/` and `frontend/`.
- Application-specific alert rules, dashboards and load tests. `assets/signoz` holds a generic sample of the originals.

## Validate locally

```bash
terraform -chdir=infra/bootstrap init -backend=false && terraform -chdir=infra/bootstrap validate
terraform -chdir=infra init -backend=false && terraform -chdir=infra validate
python3 infra/scripts/provision_signoz.py --check
```
