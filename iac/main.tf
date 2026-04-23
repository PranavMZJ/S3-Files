################################################################################
# Data Sources
################################################################################

data "aws_caller_identity" "current" {}

data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
  filter {
    name   = "default-for-az"
    values = ["true"]
  }
}

data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

################################################################################
# Locals
################################################################################

locals {
  account_id           = data.aws_caller_identity.current.account_id
  name_prefix          = "${var.user_name}-${var.project_name}"
  ami_id               = var.ec2_ami_id != "" ? var.ec2_ami_id : data.aws_ami.amazon_linux_2023.id
  mount_target_subnets = length(var.mount_target_subnet_ids) > 0 ? var.mount_target_subnet_ids : data.aws_subnets.default.ids
}

################################################################################
# S3 Bucket (versioning enabled - required for S3 Files)
################################################################################

resource "aws_s3_bucket" "s3files" {
  bucket = "${lower(local.name_prefix)}-bucket"

  tags = {
    Name = "${local.name_prefix}-bucket"
  }
}

resource "aws_s3_bucket_versioning" "s3files" {
  bucket = aws_s3_bucket.s3files.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "s3files" {
  bucket = aws_s3_bucket.s3files.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

################################################################################
# IAM Role: S3 Files File System Role (assumed by elasticfilesystem.amazonaws.com)
################################################################################

data "aws_iam_policy_document" "s3files_trust" {
  statement {
    sid     = "AllowS3FilesAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["elasticfilesystem.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:aws:s3files:${var.aws_region}:${local.account_id}:file-system/*"]
    }
  }
}

resource "aws_iam_role" "s3files_filesystem" {
  name                 = "${local.name_prefix}-s3files-role"
  assume_role_policy   = data.aws_iam_policy_document.s3files_trust.json
  permissions_boundary = "arn:aws:iam::${local.account_id}:policy/MZJTeamBoundary"

  tags = {
    Name = "${local.name_prefix}-s3files-role"
  }
}

data "aws_iam_policy_document" "s3files_filesystem" {
  statement {
    sid    = "S3BucketPermissions"
    effect = "Allow"
    actions = [
      "s3:ListBucket",
      "s3:ListBucketVersions",
    ]
    resources = [aws_s3_bucket.s3files.arn]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceAccount"
      values   = [local.account_id]
    }
  }

  statement {
    sid    = "S3ObjectPermissions"
    effect = "Allow"
    actions = [
      "s3:AbortMultipartUpload",
      "s3:DeleteObject*",
      "s3:GetObject*",
      "s3:List*",
      "s3:PutObject*",
    ]
    resources = ["${aws_s3_bucket.s3files.arn}/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceAccount"
      values   = [local.account_id]
    }
  }

  statement {
    sid    = "EventBridgeManage"
    effect = "Allow"
    actions = [
      "events:DeleteRule",
      "events:DisableRule",
      "events:EnableRule",
      "events:PutRule",
      "events:PutTargets",
      "events:RemoveTargets",
    ]
    resources = ["arn:aws:events:*:*:rule/DO-NOT-DELETE-S3-Files*"]

    condition {
      test     = "StringEquals"
      variable = "events:ManagedBy"
      values   = ["elasticfilesystem.amazonaws.com"]
    }
  }

  statement {
    sid    = "EventBridgeRead"
    effect = "Allow"
    actions = [
      "events:DescribeRule",
      "events:ListRuleNamesByTarget",
      "events:ListRules",
      "events:ListTargetsByRule",
    ]
    resources = ["arn:aws:events:*:*:rule/*"]
  }
}

resource "aws_iam_role_policy" "s3files_filesystem" {
  name   = "${local.name_prefix}-s3files-policy"
  role   = aws_iam_role.s3files_filesystem.id
  policy = data.aws_iam_policy_document.s3files_filesystem.json
}

################################################################################
# IAM Role: EC2 Instance Profile (for mounting S3 file system)
################################################################################

data "aws_iam_policy_document" "ec2_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ec2_s3files" {
  name                 = "${local.name_prefix}-ec2-role"
  assume_role_policy   = data.aws_iam_policy_document.ec2_trust.json
  permissions_boundary = "arn:aws:iam::${local.account_id}:policy/MZJTeamBoundary"

  tags = {
    Name = "${local.name_prefix}-ec2-role"
  }
}

# Managed policy: full access to S3 file systems
resource "aws_iam_role_policy_attachment" "s3files_client_full" {
  role       = aws_iam_role.ec2_s3files.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3FilesClientFullAccess"
}

# Managed policy: EFS utils (CloudWatch monitoring)
resource "aws_iam_role_policy_attachment" "efs_utils" {
  role       = aws_iam_role.ec2_s3files.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonElasticFileSystemsUtils"
}

# Inline policy: S3 object read access for the bucket
data "aws_iam_policy_document" "ec2_s3_read" {
  statement {
    sid    = "S3ObjectReadAccess"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
    ]
    resources = ["${aws_s3_bucket.s3files.arn}/*"]
  }

  statement {
    sid       = "S3BucketListAccess"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.s3files.arn]
  }
}

resource "aws_iam_role_policy" "ec2_s3_read" {
  name   = "${local.name_prefix}-ec2-s3-read"
  role   = aws_iam_role.ec2_s3files.id
  policy = data.aws_iam_policy_document.ec2_s3_read.json
}

# SSM managed policy for Session Manager access (no SSH key needed)
resource "aws_iam_role_policy_attachment" "ssm_managed" {
  role       = aws_iam_role.ec2_s3files.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "ec2_s3files" {
  name = "${local.name_prefix}-ec2-profile"
  role = aws_iam_role.ec2_s3files.name

  tags = {
    Name = "${local.name_prefix}-ec2-profile"
  }
}

################################################################################
# Security Groups
################################################################################

# Security group for EC2 instance
resource "aws_security_group" "ec2" {
  name        = "${local.name_prefix}-ec2-sg"
  description = "Security group for S3 Files handson EC2 instance"
  vpc_id      = data.aws_vpc.default.id

  tags = {
    Name = "${local.name_prefix}-ec2-sg"
  }
}

# Security group for S3 Files mount target
resource "aws_security_group" "mount_target" {
  name        = "${local.name_prefix}-mount-sg"
  description = "Security group for S3 Files mount target"
  vpc_id      = data.aws_vpc.default.id

  tags = {
    Name = "${local.name_prefix}-mount-sg"
  }
}

# EC2: inbound SSH from EC2 Instance Connect (ap-northeast-1 IP range)
# See: https://ip-ranges.amazonaws.com/ip-ranges.json (service: EC2_INSTANCE_CONNECT)
resource "aws_vpc_security_group_ingress_rule" "ec2_instance_connect" {
  security_group_id = aws_security_group.ec2.id
  cidr_ipv4         = "3.112.23.0/29"
  from_port         = 22
  to_port           = 22
  ip_protocol       = "tcp"
  description       = "Allow SSH from EC2 Instance Connect (ap-northeast-1)"

  tags = {
    Name = "${local.name_prefix}-ec2-instance-connect"
  }
}

# EC2 -> Mount Target: outbound NFS (port 2049)
resource "aws_vpc_security_group_egress_rule" "ec2_to_mount" {
  security_group_id            = aws_security_group.ec2.id
  referenced_security_group_id = aws_security_group.mount_target.id
  from_port                    = 2049
  to_port                      = 2049
  ip_protocol                  = "tcp"
  description                  = "Allow NFS to S3 Files mount target"

  tags = {
    Name = "${local.name_prefix}-ec2-to-mount"
  }
}

# EC2: outbound HTTPS (for SSM, S3, etc.)
resource "aws_vpc_security_group_egress_rule" "ec2_https" {
  security_group_id = aws_security_group.ec2.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "Allow HTTPS outbound"

  tags = {
    Name = "${local.name_prefix}-ec2-https"
  }
}

# Mount Target: inbound NFS from EC2
resource "aws_vpc_security_group_ingress_rule" "mount_from_ec2" {
  security_group_id            = aws_security_group.mount_target.id
  referenced_security_group_id = aws_security_group.ec2.id
  from_port                    = 2049
  to_port                      = 2049
  ip_protocol                  = "tcp"
  description                  = "Allow NFS from EC2 instance"

  tags = {
    Name = "${local.name_prefix}-mount-from-ec2"
  }
}

################################################################################
# EC2 Instance
################################################################################

resource "aws_instance" "s3files" {
  ami                         = local.ami_id
  instance_type               = var.ec2_instance_type
  subnet_id                   = local.mount_target_subnets[0]
  iam_instance_profile        = aws_iam_instance_profile.ec2_s3files.name
  vpc_security_group_ids      = [aws_security_group.ec2.id]
  key_name                    = var.key_pair_name != "" ? var.key_pair_name : null
  associate_public_ip_address = true

  user_data = <<-EOF
    #!/bin/bash
    yum update -y
    yum install -y amazon-efs-utils
  EOF

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 30
    encrypted   = true
  }

  tags = {
    Name = "${local.name_prefix}-ec2"
  }
}

################################################################################
# S3 Files - File System
################################################################################

resource "aws_s3files_file_system" "s3files" {
  bucket   = aws_s3_bucket.s3files.arn
  role_arn = aws_iam_role.s3files_filesystem.arn

  tags = {
    Name = "${local.name_prefix}-filesystem"
  }

  depends_on = [
    aws_s3_bucket_versioning.s3files,
    aws_iam_role_policy.s3files_filesystem,
  ]
}

################################################################################
# S3 Files - Mount Target (single, in same subnet as EC2)
################################################################################

resource "aws_s3files_mount_target" "s3files" {
  file_system_id  = aws_s3files_file_system.s3files.id
  subnet_id       = local.mount_target_subnets[0]
  security_groups = [aws_security_group.mount_target.id]
}

################################################################################
# S3 Files - Access Point
################################################################################

resource "aws_s3files_access_point" "s3files" {
  file_system_id = aws_s3files_file_system.s3files.id

  posix_user {
    gid = 1000 # ec2-user on Amazon Linux 2023
    uid = 1000 # ec2-user on Amazon Linux 2023
  }

  tags = {
    Name = "${local.name_prefix}-access-point"
  }
}
