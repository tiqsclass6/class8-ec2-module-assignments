# **Balerica Bank: Terraform Lab (SEIR Foundations, Module 1, Special Lab 4A)**

**What this lab is supposed to do:** build a small, locked-down AWS network with Terraform, run a FastAPI and GnuCOBOL banking application on an EC2 instance, validate it, govern changes through Git and saved plans, and then tear it down without losing the ability to rebuild it.

[![Terraform 1.17.3](https://img.shields.io/badge/Terraform-1.17.3-7B42BC?style=for-the-badge&logo=terraform&logoColor=white)](https://developer.hashicorp.com/terraform)
[![AWS us-east-1](https://img.shields.io/badge/AWS-us--east--1-232F3E?style=for-the-badge&logo=amazonaws&logoColor=FF9900)](https://aws.amazon.com/)
[![Python 3.9+](https://img.shields.io/badge/Python-3.9%2B-3776AB?style=for-the-badge&logo=python&logoColor=white)](https://www.python.org/)
[![FastAPI](https://img.shields.io/badge/FastAPI-009688?style=for-the-badge&logo=fastapi&logoColor=white)](https://fastapi.tiangolo.com/)
[![SQLite](https://img.shields.io/badge/SQLite-003B57?style=for-the-badge&logo=sqlite&logoColor=white)](https://www.sqlite.org/)
[![Git](https://img.shields.io/badge/Git-F05032?style=for-the-badge&logo=git&logoColor=white)](https://git-scm.com/)
![Gates 16 of 16 complete](https://img.shields.io/badge/Gates-16%2F16_complete-2EA043?style=for-the-badge)

---

## **Table of contents**

- [**1. Overview**](#1-overview)
- [**2. Requirements**](#2-requirements)
- [**3. Project folder structure**](#3-project-folder-structure)
- [**4. Steps used to complete this lab**](#4-steps-used-to-complete-this-lab)
  - [**Building the personal AMI**](#building-the-personal-ami)
  - [**Day-to-day workflow**](#day-to-day-workflow)
- [**5. Artifacts and screenshots**](#5-artifacts-and-screenshots)
- [**6. Teardown**](#6-teardown)
- [**7. Lessons learned**](#7-lessons-learned)
  - [**a. What is relatable to a customer?**](#a-what-is-relatable-to-a-customer)
  - [**b. What struggles did I have?**](#b-what-struggles-did-i-have)
  - [**c. How did I save money at teardown?**](#c-how-did-i-save-money-at-teardown)
- [**8. References**](#8-references)
  - [**a. AWS, Terraform, and Tooling documentation**](#a-aws-terraform-and-tooling-documentation)
  - [**b. Repositories**](#b-repositories)
- [**9. Troubleshooting**](#9-troubleshooting)
  - [**Commands used**](#commands-used)
  - [**Programs and failures seen**](#programs-and-failures-seen)
  - [**Configuration mismatches**](#configuration-mismatches)
- [**10. Author and contributors**](#10-author-and-contributors)

---

## **1. Overview**

This is a training lab with synthetic banking data. It has three parts:

1. **Infrastructure:** a VPC in `us-east-1` with nine subnets across three availability zones and three tiers, an internet gateway, route tables, a locked-down security group, and one `t3.micro` instance. Remote state lives in a versioned, encrypted S3 bucket.
2. **Application:** a FastAPI service running under systemd. Account lookups and payments go through GnuCOBOL programs, and the data is stored in SQLite.
3. **Operations:** a gated change process. Every change uses a saved plan, an approval by digest, a verification step, and a pull request. The lab ends with a controlled teardown that keeps the state, the AMI, and the Git history.

Start with the diagrams:

![Project workflow: change lifecycle](docs/workflow-dark.png)

![Network architecture](docs/architecture-dark.png)

Full details are in [**docs/ARCHITECTURE.md**](docs/ARCHITECTURE.md).

---

## **2. Requirements**

| **Tool**                     | **Needed for**                                 | **Version or notes**                  |
|------------------------------|------------------------------------------------|---------------------------------------|
| **Terraform**                | Building and changing infrastructure           | 1.10 or later (developed with 1.17.3) |
| **AWS Console**              | Account setup, MFA, reviewing resources        | Lab account, us-east-1                |
| **AWS CLI**                  | Verifying identity, IDs, state versions, AMI   | v2                                    |
| **Python**                   | Check scripts and the `sqlite3` fallback       | 3.9 or later                          |
| **Git**                      | Branches, commits, pull requests               | Any recent version                    |
| **GitHub CLI (`gh`)**        | Opening and merging pull requests (optional)   | Any recent version                    |
| **`sqlite3`**                | Database backup and integrity check (optional) | Python's `sqlite3` module works too   |
| **Jenkins**                  | Not used in this lab                           | —                                     |
| **GCP Console and `gcloud`** | Not used in this lab                           | —                                     |

---

## **3. Project folder structure**

```text
main-project/
├── docs/
│   ├── architecture-dark.png          network diagram (PNG)
│   ├── architecture-dark.svg          network diagram (SVG source)
│   ├── ARCHITECTURE.md
│   ├── RUNBOOK.md
│   ├── workflow-dark.png              workflow diagram (PNG)
│   ├── workflow-dark.svg              workflow diagram (SVG source)
│   └── WORKFLOW.md
├── policies/
│   └── state-bucket-policy.json
├── scripts/
│   ├── bootstrap_state.sh
│   ├── check_gate13_plan.py
│   ├── check_gate14.py
│   ├── check_gate15_plan.py
│   ├── check_gate16_plan.py
│   └── generate_backend_policy.py
├── terraform/                         run Terraform commands from here
│   ├── .terraform.lock.hcl
│   ├── backend.tf
│   ├── ec2.tf
│   ├── locals.tf
│   ├── outputs.tf
│   ├── provider.tf
│   ├── routing.tf
│   ├── security_groups.tf
│   ├── subnets.tf
│   ├── terraform.tfvars.example
│   ├── variables.tf
│   ├── versions.tf
│   └── vpc.tf
├── .gitattributes                     line-ending rules
├── .gitignore                         ignore rules
├── CHANGELOG.md                       change history
└── README.md
```

---

## **4. Steps used to complete this lab**

The lab runs through 16 gates. Each gate has its own instructions, its own saved plan where applicable, and its own check.

| **Gate**  | **Work done**                                                                                                                                  | **Check**                                              |
|-----------|------------------------------------------------------------------------------------------------------------------------------------------------|--------------------------------------------------------|
| **01–09** | Account and CLI setup, provider, project structure, variables, S3 backend with versioning and MFA-protected bucket policy, deployment identity | `terraform init`, `terraform validate`                 |
| **10**    | VPC and nine subnets                                                                                                                           | Saved plan (10 to add), apply, state list              |
| **11**    | Internet gateway, three route tables, one default route, nine associations                                                                     | Saved plan (14 to add), apply                          |
| **12**    | Security group, three rules, EC2 instance from the personal AMI                                                                                | Saved plan (5 to add), apply                           |
| **13**    | Tag change                                                                                                                                     | `scripts/check_gate13_plan.py`                         |
| **14**    | Application validation                                                                                                                         | `scripts/check_gate14.py` (read-only), payment test    |
| **15**    | Git baseline, ignore rules, drift introduced and reconciled                                                                                    | `scripts/check_gate15_plan.py`, final plan exit 0      |
| **16**    | Controlled teardown with a reviewed destroy plan                                                                                               | `scripts/check_gate16_plan.py`, independent AWS checks |

### **Building the personal AMI**

The application image was built, cleaned, and verified in a sequence of steps. The important points:

- Build from a working image, then add `balerica-bank.service` and test a restart and a reboot before capturing the AMI.
- Remove credentials and unrelated files, and keep `agents/balerica.py`, because the app imports it at startup.
- Capture the AMI only from a stopped test instance, never from a Terraform-managed one.

The full procedure is in [**docs/RUNBOOK.md**](docs/RUNBOOK.md#5-build-a-new-ami).

### **Day-to-day workflow**

Make every change on a branch, plan it, get it approved by digest, apply the saved plan, verify, record, and merge through a pull request. Full process: [**docs/WORKFLOW.md**](docs/WORKFLOW.md).

```bash
cd terraform
terraform fmt -check && terraform validate
terraform plan -out=../private/change.tfplan
terraform show ../private/change.tfplan
sha256sum ../private/change.tfplan          # record the digest for approval
terraform apply ../private/change.tfplan    # only after approval
```

---

## **5. Artifacts and screenshots**

**Diagrams** (SVG source and PNG render):

- [**docs/workflow-dark.svg**](docs/workflow-dark.svg) and [**docs/workflow-dark.png**](docs/workflow-dark.png): the change lifecycle
- [**docs/architecture-dark.svg**](docs/architecture-dark.svg) and [**docs/architecture-dark.png**](docs/architecture-dark.png): the network layout

**Evidence:**

- [**CHANGELOG.md**](CHANGELOG.md): sanitized record of every change, with approvals.
- Raw evidence (plans, outputs, state version metadata) stays in `private/`, outside the repository.

**Screenshots:** add your lab screenshots to `docs/screenshots/` and link them here.

- Terraform plan summaries for Gates 10, 11, and 12
- `curl` output from `/status` and `/accounts/100001`
- `check_gate14.py` output
- Terraform outputs and the final `terraform plan` exit 0
- AWS console view of the VPC and subnets

---

## **6. Teardown**

Teardown is destructive, so it requires written approval for the exact account, region, and resource IDs. Full steps: [**docs/RUNBOOK.md**](docs/RUNBOOK.md#7-tear-down-the-environment).

Summary:

1. Back up the database, test the restore, and store the backup outside the repository.
2. Capture the outputs and state version into `private/`.
3. Generate a destroy plan, run `scripts/check_gate16_plan.py`, and get approval of the plan digest.
4. Apply the saved plan.
5. Verify with the captured IDs: instance terminated, VPC and its dependencies gone, state at 0 addresses, state object readable, AMI and key pair intact.

Teardown keeps the S3 state bucket, the AMI and its snapshots, the key pair, and the Git history, so the environment can be rebuilt later.

---

## **7. Lessons learned**

### **a. What is relatable to a customer?**

- Banking changes need an audit trail. Every change here has a plan, an approver, a digest, and a record.
- Credentials don't belong in images. Cleaning the image and checking it again was the most important part of the AMI work.
- Backups matter even in a lab. The database lives on the instance, not in the AMI, so a teardown without a backup would have lost the test transactions.

### **b. What struggles did I have?**

- **Validation cycle:** the three subnet-number validations referenced each other, and `terraform validate` rejected them. The fix was to limit the uniqueness check to one variable.
- **Plans with no changes:** Gate 11 and 12 plans showed nothing to add because their files were still in staging folders.
- **Overly aggressive cleanup:** removing `agents/` as "unrelated" broke the service at startup. The app imports that module, and it only failed after the next restart. Test a restart after every cleanup.
- **A running process hid the failure:** `/status` passed after the cleanup only because the old process was still running in memory.
- **Changing public IPs:** a stopped and started instance gets a new IP, so the security group and URLs need updating.
- **Windows tooling:** `sqlite3` wasn't installed, and the `scp` key path with a space needed quoting.
- **Drift from a provider quirk:** the plan guard rejected a `null` versus `{}` difference on `root_block_device.tags`. It was a representation difference, but I didn't weaken the guard. My instructor accepted the rejection and documented it.

### **c. How did I save money at teardown?**

Teardown removed the running instance and its EBS root volume, so their hourly and storage charges stopped. The lab has no NAT gateway, so there was no NAT charge to remove. Two costs remain: S3 storage for state versions and the AMI's snapshot. I haven't measured the exact savings. Add the figures from Cost Explorer here once you have them.

---

## **8. References**

### **a. AWS, Terraform, and Tooling documentation**

- [**Terraform: plan command**](https://developer.hashicorp.com/terraform/cli/commands/plan)
- [**Terraform: apply command**](https://developer.hashicorp.com/terraform/cli/commands/apply)
- [**Terraform: JSON plan format**](https://developer.hashicorp.com/terraform/internals/json-format)
- [**Terraform: S3 backend**](https://developer.hashicorp.com/terraform/language/backend/s3)
- [**Amazon S3: object versioning**](https://docs.aws.amazon.com/AmazonS3/latest/userguide/Versioning.html)
- [**Amazon EC2: terminating instances**](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/terminating-instances.html)
- [**Amazon EC2: tagging resources**](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/Using_Tags.html)
- [**Git: gitignore syntax**](https://git-scm.com/docs/gitignore)

### **b. Repositories**

- [**Course assignment repository**](https://github.com/tiqsclass6/class8-ec2-module-assignments): this lab, pull requests #1–#3

---

## **9. Troubleshooting**

### **Commands used**

| **Area**             | **Command**                                                                    | **Purpose**                              |
|----------------------|--------------------------------------------------------------------------------|------------------------------------------|
| **Service status**   | `systemctl is-enabled balerica-bank.service`                                   | Confirm the unit starts at boot          |
| **Service status**   | `systemctl is-active balerica-bank.service`                                    | `active`, `activating`, or `failed`      |
| **Service logs**     | `sudo journalctl -u balerica-bank.service -n 60 --no-pager`                    | Read the traceback                       |
| **Restart**          | `sudo systemctl restart balerica-bank.service`                                 | Restart after a change                   |
| **Boot check**       | `uptime -s` and `systemctl show -p ActiveEnterTimestamp balerica-bank.service` | Confirm the service started after reboot |
| **Port check**       | `sudo ss -ltnp \| grep ':8000'`                                                | Confirm something listens on 8000        |
| **App check**        | `curl -fsS http://127.0.0.1:8000/status`                                       | Local health check                       |
| **Root-owned files** | `sudo find /opt/balerica-bank /home/ec2-user /root -xdev -type f ...`          | Look for leftover credential files       |
| **Database**         | `sqlite3 <db> 'PRAGMA integrity_check;'`                                       | Must print `ok`                          |
| **Terraform**        | `terraform validate` and `terraform fmt -check`                                | Syntax and formatting                    |
| **Terraform**        | `terraform plan -detailed-exitcode`                                            | 0 no change, 2 changes, 1 error          |
| **AWS**              | `aws sts get-caller-identity`                                                  | Confirm the account before any change    |
| **S3 state**         | `aws s3api list-object-versions --prefix module1/lab4a/terraform.tfstate`      | Find state versions                      |

### **Programs and failures seen**

| **Problem**                                           | **Cause**                                   | **Fix**                                          |
|-------------------------------------------------------|---------------------------------------------|--------------------------------------------------|
| **`ModuleNotFoundError: balerica` in a restart loop** | `agents/` removed from the image            | Restore `agents/balerica.py` and rebuild the AMI |
| **Service stuck in `activating`**                     | Startup failure with auto-restart           | Read the journal                                 |
| **`curl: (7) Failed to connect` right after start**   | App still starting                          | Wait a few seconds and retry                     |
| **`sqlite3: command not found`**                      | Not installed on Windows                    | Use Python's `sqlite3` module                    |
| **`scp` says the key file is missing**                | Path with a space not quoted                | Quote the path: `-i "/c/Users/.../mybank.pem"`   |
| **`ssh` times out on a known IP**                     | Instance is stopped, so its IP was released | `aws ec2 start-instances`, then use the new IP   |

### **Configuration mismatches**

- **Terraform version:** configuration written for 1.10 and later was tested with 1.17.3. Check `terraform version` if plans behave differently.
- **Validation cycle:** variable validation blocks can't refer to each other. Keep one uniqueness check and make the others local.
- **Provider representation:** a `null` in state versus `{}` after refresh can trip a strict plan guard. Read the plan by hand before deciding.
- **AMI owner:** the `aws_ami` data source must use `owners = ["self"]` to find your personal image.

---

## **10. Author and contributors**

| **Item**         | **Value**                                      |
|------------------|------------------------------------------------|
| **Author**       | *T.I.Q.S.*                                     |
| **Group leader** | *John Sweeney*                                 |
| **Group name**   | *jerMutants - The Brotherhood of the Wolfpack* |
| **Version**      | 1.0                                            |
| **Date**         | 2026-12-05                                     |

---
