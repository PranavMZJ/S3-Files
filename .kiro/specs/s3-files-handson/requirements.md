# S3 Files Hands-on - Requirements

## Purpose

Build a hands-on environment using Terraform to try out the new AWS S3 Files feature.
Based on the official AWS tutorial: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-getting-started.html

## Requirements

### Functional Requirements

1. **FR-1**: Create an S3 bucket with versioning and SSE-S3 encryption enabled
2. **FR-2**: Create an S3 Files file system linked to the S3 bucket
3. **FR-3**: Create mount targets in each subnet of the default VPC
4. **FR-4**: Create an S3 Files access point
5. **FR-5**: Create an EC2 instance with amazon-efs-utils pre-installed
6. **FR-6**: Grant the EC2 IAM role S3 Files client full access and S3 read permissions
7. **FR-7**: Grant the S3 Files IAM role bucket read/write and EventBridge management permissions
8. **FR-8**: Configure security groups to allow NFS traffic (port 2049)

### Non-Functional Requirements

9. **NFR-1**: Follow MZJ team naming convention (`<Username>-<Project>-<Purpose>`)
10. **NFR-2**: Follow MZJ team tagging convention (`User` and `Project` tags required)
11. **NFR-3**: Use AWS profile `terraform`
12. **NFR-4**: Maintain README.md (Japanese) and README_en.md (English) in sync
13. **NFR-5**: Use native S3 Files resources from Terraform AWS Provider v6.41+
14. **NFR-6**: Enforce IMDSv2 on EC2 and encrypt EBS volumes

## Reference Documents

- #[[file:MZJ-IAM/guide-member-ja (1).md]]
- #[[file:MZJ-IAM/guide-admin-ja (1).md]]
