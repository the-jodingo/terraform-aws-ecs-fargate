# Remote state in S3 with native state locking (Terraform 1.10+, no DynamoDB table).
# The bucket comes from backend.hcl:  terraform init -backend-config=backend.hcl
# Create the bucket once with the code in bootstrap/.
terraform {
  backend "s3" {}
}
