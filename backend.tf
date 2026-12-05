# backend.tf
# Gate 05 — Terraform Project Structure and HCL
# Gate 08 — S3 Remote Backend Bootstrap
#
# Partial S3 backend configuration. The bucket, key, region and locking
# settings are supplied at init time via backend.hcl (generated, gitignored).
#
# Initialize with: terraform init -backend-config=backend.hcl
# For structural validation only (Gates 05–07), use: terraform init -backend=false

terraform {
  backend "s3" {}
}
