# **Project Workflow**

How changes move from an idea to AWS and back into the repository. The same process applies to Terraform, the application, and documentation.

![Project workflow: change lifecycle](workflow-dark.svg)

## **Roles**

| **Role**                  | **Responsibility**                                                          |
|---------------------------|-----------------------------------------------------------------------------|
| **Operator**              | Makes the change, runs plans, runs applies after approval, records evidence |
| **Approver (instructor)** | Reviews the plan, approves the apply by digest, decides on exceptions       |
| **Reviewer**              | Reviews the pull request. May be the approver                               |

## **Branching**

- `lesson4-terraform` is the default branch. It only changes through merged pull requests.
- Each change gets its own branch, named for its purpose (for example `lab4a-gate15`, `gate16-changelog`, `file-layout`, `terraform-folder`).
- Branches stack when one depends on another. Open the first PR, then the next, and merge in order.
- Don't commit to `lesson4-terraform` directly, and don't force-push shared branches.

## **Change lifecycle**

```text
branch ──► edit ──► format and validate ──► saved plan ──► review ──► approval
                                                                        │
PR merged ◄── commit ◄── verify ◄── apply saved plan ◄──────────────────┘
```

### **1. Branch**

```bash
git switch lesson4-terraform
git pull --ff-only
git switch -c <purpose-branch>
```

### **2. Edit**

Keep each commit focused: one gate, one fix, or one doc change. Don't mix a Terraform change with a documentation change.

Keep these files out of Git. They're gitignored, and you should check before every commit:

- `terraform/terraform.tfvars`, `terraform/backend.hcl`
- `*.tfstate`, `*.tfplan`
- `.env`, `*.pem`, `*.key`
- `private/`, `gate*-evidence/`
- Database files and exports

### **3. Format and validate**

```bash
cd terraform
terraform fmt -check
terraform validate
```

Fix formatting with `terraform fmt`, then run the check again.

### **4. Saved plan**

Every infrastructure change uses a saved plan. The plan file goes in `private/` and is never committed.

```bash
terraform plan -input=false -lock-timeout=30s -out=../private/<change>.tfplan
terraform show ../private/<change>.tfplan
sha256sum ../private/<change>.tfplan
```

Check that:

- The account and workspace are correct.
- Only the expected addresses change.
- The physical IDs match what you expect.

Run the gate's checker where one exists (`scripts/check_gate13_plan.py`, `scripts/check_gate15_plan.py`, `scripts/check_gate16_plan.py`).

### **5. Approval**

The approver reviews the plan and records:

- Who approved it
- When (UTC)
- The change ID
- The exact plan digest

A plan without an approval record doesn't get applied. A changed digest means the plan is stale, and it has to be regenerated and approved again.

### **6. Apply**

Apply only the approved saved plan, after checking the digest again:

```bash
sha256sum ../private/<change>.tfplan      # must match the approved digest
terraform apply -input=false -lock-timeout=30s ../private/<change>.tfplan
```

Never use `-auto-approve` or apply a fresh plan in place of an approved one.

### **7. Verify**

- Run the gate's read-only checks (`scripts/check_gate14.py` for the application).
- Run `terraform plan -detailed-exitcode` and expect exit 0 when the change should be complete.
- Confirm resources with the IDs from the outputs, not by name.

### **8. Record**

- Add a dated entry to `CHANGELOG.md`. Keep it sanitized: no state, plan contents, credentials, IP addresses, or full account IDs.
- Keep raw evidence in `private/`. Don't commit it.

### **9. Commit and pull request**

```bash
git add -- <intended paths>
git status --short            # check that nothing sensitive is staged
git commit -m "<what changed and why>"
git push --set-upstream origin <purpose-branch>
gh pr create --base lesson4-terraform --head <purpose-branch> --title "<title>" --body-file <file>
```

The pull request description covers the change, the review notes, and anything still open. Get approval before pushing or merging, if your instructor requires it.

### **10. Merge and clean up**

After approval, merge the pull request. Then sync the local repository:

```bash
git switch lesson4-terraform
git pull --ff-only
git branch -d <purpose-branch>        # only after the PR is merged
```

## **Drift**

Drift is a difference between AWS and the configuration. Treat it as a change to review, not something to fix silently.

1. Detect it with `terraform plan -detailed-exitcode` or `-refresh-only`.
2. Decide whether it's approved (update the configuration) or unauthorized (revert it through Terraform).
3. Follow the change lifecycle above to apply the fix.

Don't use `ignore_changes`, `terraform refresh`, or `-refresh=false` to hide drift.

## **Teardown**

Teardown follows the same lifecycle, with extra steps:

1. Get written approval for the exact account, region, and resource IDs.
2. Back up the database and test the restore.
3. Capture the outputs and state version into `private/`.
4. Generate the destroy plan and run `scripts/check_gate16_plan.py` on it.
5. Get approval of the plan digest.
6. Apply the saved plan, then verify with the captured IDs.

The state bucket, the AMI, its snapshots, and the Git history are kept.

## **Documentation**

- `README.md` explains what the project is and how to start.
- `docs/ARCHITECTURE.md` describes the infrastructure and the application.
- `docs/RUNBOOK.md` gives step-by-step procedures.
- `docs/WORKFLOW.md` (this file) describes the process.
- `CHANGELOG.md` records what changed, when, and why.

Update the docs in the same pull request as the change they describe.
