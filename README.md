# Balerica Bank: Terraform Lab (SEIR Foundations, Module 1, Special Lab 4A)

Terraform configuration and operations documentation for the Balerica Bank lab. It builds a small AWS network, runs a FastAPI application with a GnuCOBOL core on EC2, and documents the process for changing and tearing down the environment.

This is a training lab. The banking data is synthetic.

## What it builds

- A VPC (`10.20.0.0/16`) in `us-east-1` with nine subnets across three tiers and three availability zones
- An internet gateway, three route tables, and their associations
- A security group that allows SSH and the application port from one client address
- One `t3.micro` instance, built from a personal AMI, running the application as a systemd service
- Remote state in S3, with versioning, native locking, and encryption

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the design.

## Repository layout

| Path | Contents |
|---|---|
| `terraform/` | Terraform configuration. Run Terraform commands from here |
| `scripts/` | Gate check scripts and the backend bootstrap |
| `policies/` | State bucket policy |
| `docs/` | Architecture, runbook, and workflow |
| `CHANGELOG.md` | Change history |
| `private/` | Local plans, data exports, and evidence. Gitignored, never committed |

## Requirements

- Terraform 1.10 or later (developed with 1.17)
- AWS CLI v2, with credentials for the lab account
- Python 3.9 or later, for the check scripts
- Git
- `sqlite3` (optional; Python's `sqlite3` module works too)

## Getting started

1. Create `terraform/backend.hcl` (gitignored) with your state bucket, key, region, `encrypt = true`, `use_lockfile = true`, and `allowed_account_ids`.
2. Copy `terraform/terraform.tfvars.example` to `terraform/terraform.tfvars` (gitignored) and fill in your values. Set `balerica_ami_id` to your own AMI.
3. Initialize the backend:
   ```bash
   cd terraform
   terraform init -backend-config=backend.hcl
   terraform validate
   ```
4. Plan and review before any change:
   ```bash
   terraform plan -out=../private/change.tfplan
   terraform show ../private/change.tfplan
   ```

Never commit `terraform.tfvars`, `backend.hcl`, state, plans, or credentials. The `.gitignore` covers these, but check `git status` before each commit.

## Common tasks

| Task | Where to look |
|---|---|
| Change infrastructure | [docs/WORKFLOW.md](docs/WORKFLOW.md) |
| Operate, back up, rebuild an AMI, or tear down | [docs/RUNBOOK.md](docs/RUNBOOK.md) |
| Understand the design | [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) |
| Check the application | `python scripts/check_gate14.py <application_url>` |
| Check a saved plan for drift | `python scripts/check_gate15_plan.py <plan>` |
| Check a teardown plan | `python scripts/check_gate16_plan.py <plan> <outputs.json>` |

## Gates

The lab is organized into gates. Each gate is one step, with its own instructions and checks.

| Gate | Topic |
|---|---|
| 01–09 | Setup, provider, project structure, variables, state backend, deployment identity |
| 10 | VPC and subnets |
| 11 | Internet gateway and routing |
| 12 | Security group and EC2 instance |
| 13 | Tag change |
| 14 | Application validation |
| 15 | Git, configuration management, and drift |
| 16 | Controlled teardown and state preservation |

## Security notes

- The state bucket requires MFA for version deletion and TLS for all requests.
- The instance requires IMDSv2 and encrypts its root volume.
- Access to SSH and the application port is limited to one client address.
- Keep secrets out of the image. Don't commit `.env` files, keys, or credentials.
- The retained image `mybank-slack-jira-integration-v3` still contains a `.env` file with service credentials. Rotate them before reusing that image.

## Status

- Gates 01–16 are complete. Gate 16 tore down the Terraform-managed environment.
- Lab 5 (Aurora PostgreSQL migration) starts from a rebuilt application network, which needs a new approved plan.
- The contents of `CHANGELOG.md` record each change and its approval.
