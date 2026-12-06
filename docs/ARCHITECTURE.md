# Architecture

This document describes the Balerica Bank lab infrastructure as built by Terraform, and the application it runs. Account IDs, IP addresses, and key names are placeholders.

![Network architecture](architecture-dark.svg)

## Overview

```text
                                 Internet (one client /32)
                                             │ SSH 22, app 8000
                                 ┌───────────────────────┐
                                 │   Internet Gateway    │
                                 └───────────────────────┘
                                             │ 0.0.0.0/0 (default route)
┌── VPC 10.20.0.0/16 · 3 availability zones · 9 subnets ───────────────────────────────────┐
│          us-east-1a                    us-east-1b                    us-east-1c          │
│                                                                                          │
│  ┌────────────────────────┐    ┌────────────────────────┐    ┌────────────────────────┐  │
│  │ Public                 │    │ Public                 │    │ Public                 │  │
│  │ 10.20.1.0/24           │    │ 10.20.2.0/24           │    │ 10.20.3.0/24           │  │
│  │ route: 0.0.0.0/0 → IGW │    │ route: 0.0.0.0/0 → IGW │    │ route: 0.0.0.0/0 → IGW │  │
│  │ EC2 balerica-bank      │    │ no workload            │    │ no workload            │  │
│  └────────────────────────┘    └────────────────────────┘    └────────────────────────┘  │
│                                                                                          │
│  ┌────────────────────────┐    ┌────────────────────────┐    ┌────────────────────────┐  │
│  │ Application            │    │ Application            │    │ Application            │  │
│  │ 10.20.11.0/24          │    │ 10.20.12.0/24          │    │ 10.20.13.0/24          │  │
│  │ route: local only      │    │ route: local only      │    │ route: local only      │  │
│  │                        │    │                        │    │                        │  │
│  └────────────────────────┘    └────────────────────────┘    └────────────────────────┘  │
│                                                                                          │
│  ┌────────────────────────┐    ┌────────────────────────┐    ┌────────────────────────┐  │
│  │ Database               │    │ Database               │    │ Database               │  │
│  │ 10.20.21.0/24          │    │ 10.20.22.0/24          │    │ 10.20.23.0/24          │  │
│  │ route: local only      │    │ route: local only      │    │ route: local only      │  │
│  │                        │    │                        │    │                        │  │
│  └────────────────────────┘    └────────────────────────┘    └────────────────────────┘  │
└──────────────────────────────────────────────────────────────────────────────────────────┘
```

The lab runs one application instance in the public tier. The private tiers exist to show the subnet design. They have no route to the internet and no NAT gateway, and nothing is deployed into them.

## Network

| Component          | Value                                                                                 |
|--------------------|---------------------------------------------------------------------------------------|
| VPC CIDR           | `10.20.0.0/16` (`locals.tf`, from `network_prefix`)                                   |
| Subnets            | 9: three tiers (public, private-1, private-2) × three AZs (`us-east-1a`, `1b`, `1c`)  |
| Subnet CIDRs       | `cidrsubnet(vpc_cidr, 8, N)`, where N comes from `*_subnet_numbers` in `variables.tf` |
| Internet Gateway   | 1, attached to the VPC                                                                |
| Route tables       | 3: public (default route to the IGW), private-1, private-2 (local routes only)        |
| Route associations | 9, one per subnet                                                                     |

Subnet numbers are validated in `variables.tf`. The public numbers must be nine unique values. Each private tier is checked for its own length and range only. Validating the three tiers against each other caused a validation cycle that `terraform validate` rejected.

## Compute and access

| Component              | Value                                                                              |
|------------------------|------------------------------------------------------------------------------------|
| Instance               | 1 × `t3.micro` in the public subnet for `us-east-1a`                               |
| AMI                    | Looked up by ID with `owners = ["self"]` (`balerica_ami_id` in `terraform.tfvars`) |
| Metadata               | IMDSv2 required (`http_tokens = "required"`)                                       |
| Root volume            | Encrypted, deleted on termination                                                  |
| Security group         | 1 group with 3 rules                                                               |
| SSH (22/tcp)           | Ingress from `allowed_client_cidr` only                                            |
| Application (8000/tcp) | Ingress from `allowed_client_cidr` only                                            |
| Egress                 | All IPv4                                                                           |

`allowed_client_cidr` must be a single `/32` address, and `variables.tf` rejects documentation ranges. Key pairs are referenced by name, and the private key stays on the operator's machine.

## Application

The application is a FastAPI service with a GnuCOBOL core. It runs on the instance as the `balerica-bank.service` systemd unit.

```text
client ──HTTP 8000──► uvicorn (FastAPI, app/main.py)
                         │
                         ├── cobol_bridge.py ──► cobol/bin/account_lookup
                         │                      cobol/bin/payment_post
                         ├── agents/balerica.py (Q&A; falls back offline if no model access)
                         └── data/bank.db (SQLite: accounts, transactions)
```

| Endpoint                     | Purpose                                                                             |
|------------------------------|-------------------------------------------------------------------------------------|
| `GET /status`                | Health and platform information                                                     |
| `GET /accounts/{account_id}` | Account record, read through the COBOL program. Includes `account` and `account_id` |
| `POST /payments`             | Posts a payment (`SwiftPayment`: `reference`, `account_id`, `amount`, `currency`)   |
| `GET /transactions`          | Transaction list                                                                    |
| `POST /ask`                  | Question answering (`agents/balerica.py`)                                           |
| `GET /openapi.json`          | API schema, used by `check_gate14.py`                                               |

The service unit runs from `/opt/balerica-bank` with `BANK_HOME` set, using `venv/bin/python -m uvicorn app.main:app --host 0.0.0.0 --port 8000`. It restarts on failure and is enabled at boot.

The image contains no `.env` file and no course scripts. `agents/balerica.py` must stay in the image, because `app/main.py` imports it at startup.

## State and backend

| Item          | Value                                                                                                                   |
|---------------|-------------------------------------------------------------------------------------------------------------------------|
| Backend       | S3, bucket `class8-tf-state-files`, key `module1/lab4a/terraform.tfstate`, region `us-east-1`                           |
| Locking       | Native S3 lock (`use_lockfile = true`)                                                                                  |
| Encryption    | SSE-S3 (AES256)                                                                                                         |
| Versioning    | Enabled. Each state write is a new version, and old versions allow restore                                              |
| Bucket policy | `policies/state-bucket-policy.json`. Requires MFA for version deletion and versioning changes, and TLS for all requests |
| Account guard | `allowed_account_ids` in the provider and the backend                                                                   |

The backend is configured with a partial block (`backend "s3" {}`) and `backend.hcl`, which stays local and is gitignored.

## Repository layout

```text
main-project/
├── terraform/     Terraform configuration (run commands from here)
├── scripts/       Gate check scripts and backend bootstrap
├── policies/      State bucket policy
├── docs/          This documentation
├── private/       Local plans, data exports and evidence (gitignored)
├── CHANGELOG.md   Change history
└── README.md
```

## Gate sequence

| Gates | Purpose                                                                                               |
|-------|-------------------------------------------------------------------------------------------------------|
| 01–09 | Account and CLI setup, provider, project structure, variables, state backend, and deployment identity |
| 10    | VPC and nine subnets                                                                                  |
| 11    | Internet gateway, route tables, routes, and associations                                              |
| 12    | Security group, rules, and EC2 instance                                                               |
| 13    | Tag change, validated by `scripts/check_gate13_plan.py`                                               |
| 14    | Application validation, `scripts/check_gate14.py` (read-only checks)                                  |
| 15    | Git, configuration management, and drift, validated by `scripts/check_gate15_plan.py`                 |
| 16    | Controlled teardown, validated by `scripts/check_gate16_plan.py`                                      |

Gates 10–12 each use a saved plan, reviewed and applied in order. The gates 13 and 15 scripts check the saved plan for the approved change only.
