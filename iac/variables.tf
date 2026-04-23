variable "aws_region" {
  description = "AWSリージョン"
  type        = string
  default     = "us-east-1"
}

variable "user_name" {
  description = "自分のIAM Username（タグ付けと命名に使用）"
  type        = string
}

variable "project_name" {
  description = "プロジェクト名（タグ付けと命名に使用）"
  type        = string
  default     = "s3files-handson"
}

variable "ec2_instance_type" {
  description = "EC2インスタンスタイプ"
  type        = string
  default     = "t3.micro"
}

variable "ec2_ami_id" {
  description = "EC2 AMI ID（未指定の場合は最新のAmazon Linux 2023を自動取得）"
  type        = string
  default     = ""
}

variable "key_pair_name" {
  description = "EC2 key pair name (for SSH access). Leave empty to use SSM Session Manager instead."
  type        = string
  default     = ""
}

variable "mount_target_subnet_ids" {
  description = "S3 Files mount target subnet IDs. S3 Files is not available in all AZs. If empty, all default VPC subnets are used."
  type        = list(string)
  default     = []
}
