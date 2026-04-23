# S3 Files Hands-on - Design

## Architecture

```
┌─────────────────────────────────────────────────────────┐
│                    Default VPC                          │
│                                                         │
│  ┌──────────────┐     NFS:2049     ┌────────────────┐  │
│  │  EC2 Instance │ ──────────────► │ Mount Target(s) │  │
│  │  (AL2023)     │                 │ (per subnet)    │  │
│  │  efs-utils    │                 └───────┬─────────┘  │
│  └──────┬───────┘                          │            │
│         │                                  │            │
│         │ IAM Instance Profile             │            │
│         │ - S3FilesClientFullAccess        │            │
│         │ - S3 Read (inline)               │            │
│         │ - SSM Managed                    │            │
│         │ - EFS Utils                      │            │
│         │                                  │            │
└─────────┼──────────────────────────────────┼────────────┘
          │                                  ▼
          ▼                       ┌───────────────────────┐
  ┌───────────────┐               │ S3 Files File System  │
  │ S3 Bucket     │◄─── sync ────│ + Access Point        │
  │ (versioned)   │              │                       │
  │ (SSE-S3)      │              │ IAM Role:             │
  └───────────────┘              │ - S3 R/W              │
                                 │ - EventBridge Manage  │
                                 └───────────────────────┘
```

## Terraform File Structure

| File | Contents |
|------|----------|
| `iac/versions.tf` | Provider config (AWS v6.41+, profile=terraform, default_tags) |
| `iac/variables.tf` | Input variables (user_name, project_name, aws_region, key_pair_name, etc.) |
| `iac/main.tf` | All resource definitions |
| `iac/outputs.tf` | Output values (IDs, ARNs, mount command, etc.) |
| `iac/terraform.tfvars.example` | Variable template |

## Resource Dependency Graph

```
aws_s3_bucket
  └─► aws_s3_bucket_versioning
  └─► aws_s3_bucket_server_side_encryption_configuration
  └─► aws_iam_role.s3files_filesystem (policy references bucket ARN)
        └─► aws_s3files_file_system (depends on versioning + role policy)
              └─► aws_s3files_mount_target (for_each subnet)
              └─► aws_s3files_access_point

aws_iam_role.ec2_s3files
  └─► aws_iam_instance_profile
        └─► aws_instance

aws_security_group.ec2 ◄──► aws_security_group.mount_target
```

## Security Design

- EC2: IMDSv2 enforced, EBS encrypted
- S3: SSE-S3 encryption, versioning enabled
- Network: Least-privilege security groups (NFS 2049 only)
- IAM: Policies designed with principle of least privilege
- Access via SSM Session Manager (no SSH required)

## Requirements Traceability

| Requirement | Implementation |
|-------------|----------------|
| FR-1 | `aws_s3_bucket` + `aws_s3_bucket_versioning` + `aws_s3_bucket_server_side_encryption_configuration` |
| FR-2 | `aws_s3files_file_system` |
| FR-3 | `aws_s3files_mount_target` (for_each) |
| FR-4 | `aws_s3files_access_point` |
| FR-5 | `aws_instance` + user_data |
| FR-6 | `aws_iam_role.ec2_s3files` + policy attachments |
| FR-7 | `aws_iam_role.s3files_filesystem` + inline policy |
| FR-8 | `aws_security_group.ec2` + `aws_security_group.mount_target` |
| NFR-1 | `local.name_prefix` pattern |
| NFR-2 | `provider.default_tags` |
| NFR-3 | `provider.profile = "terraform"` |
| NFR-4 | README.md + README_en.md + hook |
| NFR-5 | `aws ~> 6.41` in versions.tf |
| NFR-6 | `metadata_options.http_tokens = "required"` + `root_block_device.encrypted = true` |
