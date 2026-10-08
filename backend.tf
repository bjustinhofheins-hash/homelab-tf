# State lives in Garage (S3-compatible), run by the separate bootstrap/ stack.
# Credentials come from backend.hcl (gitignored):
#   terraform init -backend-config=backend.hcl
terraform {
  backend "s3" {
    bucket = "terraform-state"
    key    = "homelab-tf/terraform.tfstate"
    region = "garage"

    endpoints = {
      s3 = "http://127.0.0.1:3900"
    }

    # Garage isn't AWS: skip the AWS-specific checks
    use_path_style              = true
    skip_credentials_validation = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_s3_checksum            = true

    # Lock file in the bucket so two runs can't collide
    use_lockfile = true
  }
}
