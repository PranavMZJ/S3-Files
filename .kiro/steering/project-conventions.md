---
inclusion: auto
---

# S3 Files Hands-on Project Conventions

## Project Overview

This project builds an Amazon S3 Files (S3 file system) hands-on environment using Terraform.
Based on the official AWS tutorial: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-getting-started.html

## Language Conventions

- The default README (README.md) is written in Japanese
- The English version is README_en.md
- Both READMEs must always be kept in sync

## AWS Profile

- The Terraform AWS provider must use `profile = "terraform"`

## Resource Naming Convention (MZJ Team Rules)

All AWS resources must follow this naming pattern:

```
<Username>-<Project>-<Purpose>
```

- Use the Terraform variables `user_name` and `project_name` for naming
- S3 bucket names must be lowercase only

### Examples

| Service | Resource Name Example |
|---------|----------------------|
| S3 Bucket | `hong-s3files-handson-bucket` |
| EC2 Instance (Name tag) | `hong-s3files-handson-ec2` |
| IAM Role | `hong-s3files-handson-s3files-role` |
| Security Group | `hong-s3files-handson-sg` |

## Tagging Convention (MZJ Team Rules - Mandatory)

All AWS resources **must** have the following two tags:

| Tag Key | Value | Required |
|---------|-------|----------|
| `User` | Your IAM Username (must match exactly) | **Required** |
| `Project` | Project name | **Required** |

- Resources created without tags will be **denied** (enforced by MZJTeamBoundary policy)
- Using someone else's name in the `User` tag will be **denied**

### Terraform Implementation

```hcl
# Define common tags in locals
locals {
  common_tags = {
    User    = var.user_name
    Project = var.project_name
  }
}

# Apply tags = local.common_tags to all resources
# Setting default_tags in the provider block is also recommended
```

**IAM Role Requirement:** All IAM roles created by team members **must** include `permissions_boundary` pointing to `MZJTeamBoundary`. Roles created without this boundary will be **denied** by the MZJTeamBoundary policy.

```hcl
resource "aws_iam_role" "example" {
  name                 = "${local.name_prefix}-example-role"
  assume_role_policy   = data.aws_iam_policy_document.example.json
  permissions_boundary = "arn:aws:iam::${local.account_id}:policy/MZJTeamBoundary"
}
```

## Terraform Conventions

- All Terraform files are placed in the `iac/` directory
- File structure: `iac/main.tf`, `iac/variables.tf`, `iac/outputs.tf`, `iac/versions.tf`
- Use snake_case for resource names
- Variables must always have `description` and `type` defined
- AWS provider profile must be `terraform`
- Run terraform commands from within the `iac/` directory
- Follow the tagging and naming rules from #[[file:MZJ-IAM/guide-member-ja (1).md]]
