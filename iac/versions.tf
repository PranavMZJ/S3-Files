terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.41"
    }
  }
}

provider "aws" {
  profile = "terraform"
  region  = var.aws_region

  default_tags {
    tags = {
      User    = var.user_name
      Project = var.project_name
    }
  }
}
