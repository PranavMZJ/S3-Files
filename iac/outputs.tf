output "s3_bucket_name" {
  description = "S3バケット名"
  value       = aws_s3_bucket.s3files.id
}

output "s3_bucket_arn" {
  description = "S3バケットARN"
  value       = aws_s3_bucket.s3files.arn
}

output "s3files_role_arn" {
  description = "S3 Filesファイルシステム用IAMロールARN"
  value       = aws_iam_role.s3files_filesystem.arn
}

output "s3files_file_system_id" {
  description = "S3 FilesファイルシステムID"
  value       = aws_s3files_file_system.s3files.id
}

output "s3files_file_system_arn" {
  description = "S3 FilesファイルシステムARN"
  value       = aws_s3files_file_system.s3files.arn
}

output "s3files_mount_target_id" {
  description = "S3 Files mount target ID"
  value       = aws_s3files_mount_target.s3files.id
}

output "s3files_access_point_id" {
  description = "S3 FilesアクセスポイントID"
  value       = aws_s3files_access_point.s3files.id
}

output "ec2_instance_id" {
  description = "EC2インスタンスID"
  value       = aws_instance.s3files.id
}

output "ec2_instance_private_ip" {
  description = "EC2 instance private IP"
  value       = aws_instance.s3files.private_ip
}

output "ec2_instance_public_ip" {
  description = "EC2 instance public IP (for EC2 Instance Connect)"
  value       = aws_instance.s3files.public_ip
}

output "ec2_security_group_id" {
  description = "EC2セキュリティグループID"
  value       = aws_security_group.ec2.id
}

output "mount_target_security_group_id" {
  description = "マウントターゲット用セキュリティグループID"
  value       = aws_security_group.mount_target.id
}

output "vpc_id" {
  description = "VPC ID"
  value       = data.aws_vpc.default.id
}

output "aws_region" {
  description = "AWSリージョン"
  value       = var.aws_region
}

output "mount_command" {
  description = "EC2上でファイルシステムをマウントするコマンド"
  value       = "sudo mkdir -p /mnt/s3files && sudo mount -t s3files ${aws_s3files_file_system.s3files.id}:/ /mnt/s3files"
}
