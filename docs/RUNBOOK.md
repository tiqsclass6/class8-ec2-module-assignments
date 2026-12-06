# **Runbook**

Step-by-step procedures for operating the Balerica Bank lab. Account IDs, IP addresses, and key names are placeholders. Replace them with your own values, and keep real values out of the repository.

All Terraform commands run from `terraform/`. All scripts run from `main-project/`.

## **Before you start**

Confirm these before any change:

```bash
aws sts get-caller-identity --region us-east-1 --query Account --output text   # must equal your expected account
cd terraform
terraform workspace show                                                       # must be: default
terraform validate
git status --short                                                             # should show only intended changes
```

If the account or workspace is wrong, stop. Do not run Terraform.

## **1. Plan and apply a change**

Every change uses a saved plan.

```bash
cd terraform
terraform plan -input=false -lock-timeout=30s -out=../private/change.tfplan
terraform show ../private/change.tfplan          # review every address and action
```

Check the summary line, the resource addresses, and the physical IDs. Your approver checks the same things and records the plan's SHA-256 digest:

```bash
sha256sum ../private/change.tfplan
```

Apply only that saved plan, after approval:

```bash
terraform apply -input=false -lock-timeout=30s ../private/change.tfplan
```

A saved-plan apply does not prompt again. If the plan is stale (state or AWS changed), Terraform refuses it. Regenerate the plan, review it again, and get a new approval.

Never use `-auto-approve`, `-target`, `-lock=false`, or a plan you didn't review.

## **2. Verify the application**

Using the Terraform outputs:

```bash
cd terraform
APP_URL=$(terraform output -raw application_url)
curl -fsS "$APP_URL/status"
curl -fsS "$APP_URL/accounts/100001"
python ../scripts/check_gate14.py "$APP_URL"
```

Expected: `/status` returns `"api":"online"`, the account lookup returns `account_id` and `account`, and every check in `check_gate14.py` passes.

`check_gate14.py` only runs read-only checks. A payment test is a separate step and changes the database.

## **3. Check for drift**

Drift is a difference between AWS and the configuration. It can come from a console change or a CLI change.

```bash
cd terraform
terraform plan -input=false -lock-timeout=30s -detailed-exitcode
echo "exit: $?"
```

- **0:** no drift. Nothing to do.
- **2:** changes are pending. Review them, then decide whether to accept or revert them.
- **1:** an error. Investigate before doing anything else.

Use `-refresh-only` to see external changes without touching AWS. Don't apply a refresh-only plan to fix drift. It only updates the recorded state.

Remove unauthorized drift by applying a reviewed plan, or by a documented CLI change if your instructor approves it. Then run the plan again to confirm exit 0.

## **4. Back up the database**

The SQLite database lives on the instance at `/opt/balerica-bank/data/bank.db`. It isn't in the AMI, and the AMI doesn't contain later transactions.

Take a consistent backup while the service is stopped:

```bash
sudo systemctl stop balerica-bank.service
BK=/home/ec2-user/bank-$(date -u +%Y%m%dT%H%M%SZ).db
sqlite3 /opt/balerica-bank/data/bank.db ".backup '$BK'"
sqlite3 "$BK" 'PRAGMA integrity_check;'     # must print: ok
sha256sum "$BK"
sudo systemctl start balerica-bank.service
```

Copy the file to private storage on your workstation, outside the repository, and check the hash:

```bash
scp -i <KEY_PATH> ec2-user@<INSTANCE_IP>:"$BK" ~/private-backups/
sha256sum ~/private-backups/<backup-file>
```

On Windows without the `sqlite3` command, use Python to check a copy:

```bash
python -c "import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); print(c.execute('PRAGMA integrity_check').fetchone()[0])" <copy>
```

Test a restore on a scratch copy. Never restore over the live file.

## **5. Build a new AMI**

Use this after changing the application code or the image contents.

1. Launch a test instance from the current AMI. Use a temporary security group that allows SSH and port 8000 only from your IP.
2. Make the change and restart the service: `sudo systemctl restart balerica-bank.service`.
3. Reboot once: `sudo reboot`. After reconnecting, confirm the service started after boot (`uptime -s` against `ActiveEnterTimestamp`) and that `/accounts/100001` still works.
4. Remove secrets and unrelated files, and keep `app/`, `cobol/`, `data/`, `venv/`, `agents/balerica.py`, and the unit file. Check with:

   ```bash
   sudo find /opt/balerica-bank /home/ec2-user /root -xdev -type f \( -name '.env' -o -name 'credentials' -o -name '*.pem' -o -name 'id_rsa' -o -name 'id_ed25519' -o -name '.git-credentials' \) -print
   ```

5. Stop the instance, create the AMI, and wait for it to become available:

   ```bash
   aws ec2 stop-instances --instance-ids <TEST_INSTANCE_ID> --region us-east-1
   aws ec2 wait instance-stopped --instance-ids <TEST_INSTANCE_ID> --region us-east-1
   aws ec2 create-image --instance-id <TEST_INSTANCE_ID> --name <AMI_NAME> --region us-east-1
   aws ec2 wait image-available --image-ids <NEW_AMI_ID> --region us-east-1
   ```

6. Set `balerica_ami_id` in `terraform/terraform.tfvars` and make a replacement plan. The instance is replaced, so its public IP changes.
7. Terminate the test instance and delete its temporary security group.

Never capture an AMI from a Terraform-managed instance. Stopping it causes state drift.

## **6. Restore the state**

Terraform state is versioned in S3. To restore a previous state version:

```bash
aws s3api list-object-versions --bucket class8-tf-state-files --prefix module1/lab4a/terraform.tfstate \
  --query 'Versions[].[VersionId,LastModified]' --output text
aws s3api copy-object --bucket class8-tf-state-files --key module1/lab4a/terraform.tfstate \
  --copy-source "class8-tf-state-files/module1/lab4a/terraform.tfstate?versionId=<VERSION_ID>"
```

Only do this with approval. Restoring state does not restore AWS resources. If the restored state points at resources that no longer exist, the next plan will show them as missing. Check with `terraform plan` before applying anything.

## **7. Tear down the environment**

Teardown is destructive. Get written approval for the exact account, region, and resource IDs before starting. Follow the controlled teardown in `scripts/check_gate16_plan.py`.

```bash
cd terraform
terraform plan -destroy -input=false -lock-timeout=30s -out=../private/destroy.tfplan
terraform show ../private/destroy.tfplan
python ../scripts/check_gate16_plan.py ../private/destroy.tfplan <outputs.json>
sha256sum ../private/destroy.tfplan
```

Before the apply:

1. Back up the database (section 4) and test the restore.
2. Capture the outputs, the instance and VPC details, and the state version into `private/`.
3. Get approval of the plan digest.

After the apply, confirm with the captured IDs:

- The instance is `terminated`.
- The VPC, subnets, route tables, security group, and internet gateway are gone.
- `terraform state list` shows 0 addresses.
- The state object is still readable, and bucket versioning is enabled.
- The AMI and its snapshot, and the key pair, still exist.

Do not delete the state bucket, the AMI, or the Git history.

## **Troubleshooting**

| **Symptom**                                                            | **Cause**                                                                        | **Fix**                                                                                                    |
|------------------------------------------------------------------------|----------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------|
| **`terraform validate` reports `Cycle` on the subnet variables**       | Validation blocks reference each other                                           | Keep the nine-unique check on `public_subnet_numbers` only. Private checks test their own length and range |
| **Plan shows 29 to add after a teardown**                              | Expected: the state is empty and the configuration still declares everything     | Do not apply it. Rebuilding needs a new approved plan                                                      |
| **Plan shows 29 to add when you expected no changes**                  | Gate 11 or 12 `.tf` files were moved out of `terraform/`, or the state was reset | Check which `.tf` files are in `terraform/` and compare `terraform state list` with the expected count     |
| **SSH connects, but port 8000 refuses**                                | The service isn't running on the instance                                        | `sudo journalctl -u balerica-bank.service -n 50 --no-pager`                                                |
| **Service restart loop, `ModuleNotFoundError: balerica`**              | `agents/` was removed from the image                                             | Restore `agents/balerica.py` and rebuild the AMI                                                           |
| **Service stays in `activating`**                                      | Startup is failing and restarting                                                | Read the journal. It will show the import or config error                                                  |
| **`/accounts` returns `account` but not `account_id` (Gate 14 fails)** | The image predates the `account_id` fix                                          | Apply the fix, test on the instance, and rebuild the AMI                                                   |
| **`/ask` answers offline**                                             | No model access, usually because credentials were removed                        | Expected without credentials. Core banking endpoints still work                                            |
| **Instance IP changed after stop/start**                               | Public IPs are not kept across stop/start                                        | Read the new IP from `terraform output application_url`, or describe the instance                          |
| **`sqlite3: command not found` on Windows**                            | No `sqlite3` binary                                                              | Use Python's `sqlite3` module                                                                              |
| **Plan guard rejects a plan on `root_block_device.tags`**              | The provider reports `null` in state and `{}` after refresh                      | Review the plan by hand. Record the decision with the instructor                                           |
| **`git add --renormalize` does nothing**                               | It needs a path                                                                  | Use `git add --renormalize .` only after a dry run                                                         |
