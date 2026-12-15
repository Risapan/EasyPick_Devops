terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # State is kept in S3 so it survives if the Jenkins machine is wiped.
  # The bucket name is given at init:
  #   terraform -chdir=infra init -backend-config="bucket=<your-bucket>"
  backend "s3" {
    key          = "easypick/terraform.tfstate"
    region       = "ap-southeast-2"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = "EasyPick"
      ManagedBy = "Terraform"
    }
  }
}
