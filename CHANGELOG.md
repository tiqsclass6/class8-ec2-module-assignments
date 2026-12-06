# **CHANGELOG: Balerica Bank, SEIR Module 1 Special Lab 4A**

Sanitized record of configuration, infrastructure, and application changes. No credentials, raw state, plan JSON, IP addresses, or full account IDs are recorded here. See `gate16-evidence/` (gitignored) for Gate 15 evidence.

## **Configuration (Terraform)**

### **Backend and state**

- `backend.tf` uses a partial S3 backend configuration (`backend "s3" {}`). Values are supplied from the gitignored `backend.hcl`.
- State bucket: `class8-tf-state-files`, key `module1/lab4a/terraform.tfstate`, native S3 locking (`use_lockfile = true`), SSE-S3 encryption, versioning enabled.
- State bucket policy adds MFA conditions to `s3:DeleteObjectVersion` and `s3:PutBucketVersioning`, and requires TLS (`aws:SecureTransport`) on all actions. MFA Delete was not available to the CLI identity, so the bucket policy was used instead.
- CloudTrail S3 object-level data events enabled for the state bucket prefix (instructor approved).

### **Variables and validation**

- `variables.tf`: the nine-unique-subnet check exists only on `public_subnet_numbers`. The private subnet validations check only their own length and range. This removed a validation cycle that `terraform validate` reported.

### **Gate staging**

- Gate 10: `vpc.tf`, `subnets.tf`, `outputs.tf` (VPC and subnet outputs).
- Gate 11: `routing.tf` (internet gateway, three route tables, one public default route, nine associations). Staged in `gates/gate11/` until its apply.
- Gate 12: `security_groups.tf` and `ec2.tf` (security group, three rules, EC2 instance). Staged in `gates/gate12/` until its apply.
- Each gate used a saved plan (`-out`), reviewed before apply. Gate 11 and 12 outputs are in `outputs.tf`, enabled after each apply.

### **EC2 and AMI**

- `ec2.tf` uses `data "aws_ami" "balerica"` with `owners = ["self"]` and `balerica_ami_id` from `terraform.tfvars`.
- Instance: `t3.micro`, IMDSv2 required (`http_tokens = "required"`), encrypted root volume, `depends_on` on the route, associations, and security group rules.
- Security group: SSH (22) and application (8000) ingress limited to the approved client CIDR. Egress to `0.0.0.0/0`.
- `terraform.tfvars`: `balerica_ami_id` set to `ami-02289d32422fd1ce4` (balerica-bank-v3). This is the AMI used by the current Gate 12 instance.

### **Version control hygiene**

- `main-project/.gitignore` covers state, saved plans, `terraform.tfvars`, `backend.hcl`, `.env`, keys, Python environments, database files, transaction exports, `openapi.json`, `gate*-evidence/`, and crash logs. The example tfvars and provider lock file are committed.
- Repository: local branch `lab4a-gate15`, from baseline commit `c32fd06`. Not pushed.

## **Application (Balerica Bank)**

### **AMI build history**

- Builder image (Gate 04) from the `mybank-slack-jira-integration-v2` lineage. Used to verify app files, COBOL binaries, `cobc`, and the venv.
- `balerica-bank.service` (systemd, from Gate 04 section 7) added. The unit uses `/opt/balerica-bank/venv/bin/python -m uvicorn app.main:app --host 0.0.0.0 --port 8000`, with `BANK_HOME` set. Enabled on boot. Reboot-tested.
- First clean-up removed `agents/`, but the app imports `agents/balerica.py` at startup. This caused a service failure after the cleanup. The module was restored from the image that still had it, after review.
- Final AMI: `ami-02289d32422fd1ce4` (balerica-bank-v3). Includes `agents/balerica.py`, the working `venv/`, the COBOL binaries, and the database. The `.env` file and the unrelated course scripts were removed. Reboot-tested.

### **Code changes**

- `app/main.py`: the `GET /accounts/{account_id}` response now includes `account_id` alongside `account`. This was required by the Gate 14 contract. `account` is kept so existing clients still work.

### **Cleanup and deregistration (instructor approved)**

- Removed from the builder and the image: `.env` files, Jira and Slack scripts, `hw*.py` exercises, `incident.py`, `jira.py`, `slack.py`, the broken `.venv`, `swift/`, and `__pycache__`.
- Deregistered: `ami-057a47b5f841604dc` (`mybank-lesson4-gate4`), `ami-0b9e434ffb3cc20af` (balerica-bank-v1), `ami-0c2bf422a2ce89369` (balerica-bank-v2). Snapshots for v1 and v2 deleted.
- Terminated: the Gate 04 builder instance (it referenced a deregistered AMI), and the temporary test instance and its security group.
- Kept by instructor direction: `ami-01779954dd25b328c` (`mybank-slack-jira-integration-v3`). This image still contains a `.env` file with Jira and Slack credentials. Credentials in that image should be rotated.
- Not touched: `ami-059f7f172a3ae455b` (`lab-1c-golden-ami`), which belongs to a different project.

## **Verification results**

| **Gate**    | **Result**                                                                                  |
|-------------|---------------------------------------------------------------------------------------------|
| **Gate 10** | Applied: 10 added (VPC and nine subnets)                                                    |
| **Gate 11** | Applied: 14 added (internet gateway, route tables, routes, associations)                    |
| **Gate 12** | Applied: 5 added. Instance later replaced to use the final AMI (1 added, 1 destroyed)       |
| **Gate 14** | Read-only checks pass. Payment test posted once (test transaction in the lab database)      |
| **Gate 15** | Drift tag added and removed. Plan guard rejection accepted by instructor. Final plan exit 0 |
| **Gate 16** | Controlled teardown completed. 29 destroyed; independent AWS checks and state checks pass   |

## **Gate 16: Controlled teardown (change G16-TEARDOWN-01)**

Approved by the instructor. Stakeholder notification not required.

### **Preparation**

- Preflight: account, workspace, backend, and `terraform validate` checked. Convergence plan exit 0 before teardown.
- Database backup: the app was stopped briefly, a consistent SQLite backup was taken with `.backup`, the app was restarted, and the copy was stored in private storage outside the repository. Integrity check `ok`. Restore test passed on the copy: 3 accounts, 27 transactions. The backup includes the Gate 14 test payment.
- Pre-teardown evidence captured to a private folder outside the repository: outputs, addresses, instance, VPC, ENIs, volumes, state object, and state versions.
- Checks confirmed the VPC is not the default VPC, the instance ENI is attached to the instance, the instance volume is set to delete on termination, and the state object is versioned.

### **Destruction**

- Destroy plan generated and reviewed: 0 to add, 0 to change, 29 to destroy.
- `check_gate16_plan.py` passed: 29 exact addresses, delete-only, physical IDs matched outputs.
- Instructor approved the plan by digest. Before apply, the digest, account, workspace, and state version were verified again.
- Apply: 0 added, 0 changed, 29 destroyed.

### **Verification**

- State: 0 managed addresses, no outputs. The state object is readable and has a new current version. Previous versions are retained.
- AWS (checked by captured ID): instance terminated. VPC, subnets, route tables, security group, internet gateway, ENIs, and root volume are gone.
- Destroy-plan convergence: exit 0.
- Preserved: S3 state bucket with versioning enabled, AMI `ami-02289d32422fd1ce4` (available, snapshot completed), key pair, and the Git repository (clean).

### **Not checked**

- The original Bash-created VPC. Its ID is not in the lab records, so it wasn't captured or verified. Confirm with the instructor if it needs checking.
- The Gate 16 demonstration normal plan (exit 2) was not run, per the gate's instruction not to apply it.

## **Known open items**

- Business and infrastructure review (instructor).
- Credential rotation for Jira and Slack, in the retained `mybank-slack-jira-integration-v3` image.
- Decision on recording the plan guard rejection (`root_block_device.tags`, null versus empty map) as an accepted lab exception.
- Instructor approval for any push of the Gate 16 changelog update.
- Confirmation of the original Bash-created VPC status.
