# S3 Files Hands-on - Tasks

## Task List

- [x] Task 1: Terraform project initial setup
  - versions.tf: AWS Provider v6.41+, profile=terraform, default_tags
  - variables.tf: user_name, project_name, aws_region, key_pair_name, etc.
  - terraform.tfvars.example: Create variable template
  - Requirements: NFR-3, NFR-5

- [x] Task 2: S3 bucket setup
  - aws_s3_bucket: Bucket name following MZJ naming convention
  - aws_s3_bucket_versioning: Enable versioning
  - aws_s3_bucket_server_side_encryption_configuration: SSE-S3 encryption
  - Requirements: FR-1, NFR-1, NFR-2

- [x] Task 3: IAM role setup (for S3 Files)
  - aws_iam_role: Trust policy for elasticfilesystem.amazonaws.com
  - aws_iam_role_policy: Inline policy for S3 read/write + EventBridge management
  - Requirements: FR-7, NFR-1, NFR-2

- [x] Task 4: IAM role setup (for EC2)
  - aws_iam_role: Trust policy for ec2.amazonaws.com
  - AmazonS3FilesClientFullAccess managed policy
  - AmazonElasticFileSystemUtils managed policy
  - S3 read inline policy
  - AmazonSSMManagedInstanceCore managed policy
  - aws_iam_instance_profile
  - Requirements: FR-6, NFR-1, NFR-2

- [x] Task 5: Security group setup
  - EC2 SG: NFS(2049) outbound + HTTPS(443) outbound
  - Mount target SG: NFS(2049) inbound (from EC2 SG)
  - Requirements: FR-8, NFR-1, NFR-2

- [x] Task 6: EC2 instance setup
  - Amazon Linux 2023 AMI auto-lookup
  - user_data installs amazon-efs-utils
  - IMDSv2 enforced, EBS encrypted
  - Requirements: FR-5, NFR-1, NFR-2, NFR-6

- [x] Task 7: S3 Files resource setup
  - aws_s3files_file_system: Create file system
  - aws_s3files_mount_target: Create mount target per subnet
  - aws_s3files_access_point: Create access point
  - Requirements: FR-2, FR-3, FR-4

- [x] Task 8: Outputs definition
  - Output all resource IDs/ARNs
  - Output mount command
  - Requirements: FR-2, FR-3

- [x] Task 9: Documentation
  - README.md (Japanese)
  - README_en.md (English)
  - Keep both in sync
  - Requirements: NFR-4

- [x] Task 10: Kiro feature setup
  - Steering: Project conventions (auto-loaded)
  - Hooks: Terraform validate/fmt, MZJ convention check, README sync
  - Spec: Requirements, design, tasks
  - Requirements: NFR-1, NFR-2, NFR-4
