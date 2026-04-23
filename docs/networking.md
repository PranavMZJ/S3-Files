# Networking & Security Groups

This document explains how network traffic flows in the S3 Files hands-on environment and how the security groups are configured.

## Network Flow Overview

```mermaid
sequenceDiagram
    participant EC2 as EC2 Instance<br/>(EC2 SG)
    participant MT as Mount Target<br/>(Mount Target SG)
    participant FS as S3 Files<br/>File System
    participant S3 as S3 Bucket

    Note over EC2: sudo mount -t s3files fs-xxx:/ /mnt/s3files

    EC2->>MT: NFS request (TCP 2049)
    Note right of EC2: EC2 SG allows outbound 2049<br/>to Mount Target SG

    MT->>FS: Forward NFS to file system
    Note right of MT: Mount Target SG allows<br/>inbound 2049 from EC2 SG

    FS->>S3: Sync (read/write objects)
    Note right of FS: Uses File System IAM Role<br/>(not network traffic — AWS internal API)

    S3-->>FS: Object data
    FS-->>MT: File data
    MT-->>EC2: NFS response

    Note over EC2: echo "hello" > /mnt/s3files/test.txt

    EC2->>MT: NFS write (TCP 2049)
    MT->>FS: Forward write
    FS->>S3: PutObject (async sync, ~1 min)
```

## How It Works

When you run `mount -t s3files`, the `amazon-efs-utils` client on the EC2 instance establishes an **NFS connection** (TCP port 2049) to the mount target. The mount target is an ENI (Elastic Network Interface) that lives in a specific subnet and availability zone within your VPC.

The traffic flow has two distinct layers:

### Layer 1: EC2 ↔ Mount Target (NFS over VPC network)

This is real network traffic inside your VPC. The EC2 instance sends NFS protocol requests to the mount target's ENI. This is where security groups come into play — they control whether this traffic is allowed.

### Layer 2: File System ↔ S3 Bucket (AWS internal API)

This is **not** VPC network traffic. The S3 Files service syncs data between the file system and S3 using internal AWS APIs (S3 PutObject, GetObject, etc.) via the IAM role you provide. Security groups don't apply here — it's controlled entirely by IAM policies.

## Security Groups

We use two security groups with a minimal, reference-based configuration:

### EC2 Security Group (`<user>-<project>-ec2-sg`)

| Direction | Protocol | Port | Destination | Purpose |
|-----------|----------|------|-------------|---------|
| Outbound | TCP | 2049 | Mount Target SG | NFS traffic to S3 Files mount target |
| Outbound | TCP | 443 | 0.0.0.0/0 | HTTPS for SSM, S3 direct reads, AWS APIs |

**No inbound rules.** The EC2 instance doesn't accept any incoming connections. Access is via SSM Session Manager (outbound HTTPS), not SSH.

### Mount Target Security Group (`<user>-<project>-mount-sg`)

| Direction | Protocol | Port | Source | Purpose |
|-----------|----------|------|--------|---------|
| Inbound | TCP | 2049 | EC2 SG | Accept NFS connections from EC2 |

**No outbound rules needed.** The mount target only needs to accept incoming NFS connections. Response traffic is automatically allowed by security group stateful tracking.

### Why Reference-Based Rules?

Instead of using CIDR blocks (IP ranges), the rules reference the other security group by ID:

```hcl
# EC2 outbound: "allow NFS to anything in the mount target SG"
resource "aws_vpc_security_group_egress_rule" "ec2_to_mount" {
  security_group_id            = aws_security_group.ec2.id
  referenced_security_group_id = aws_security_group.mount_target.id
  from_port                    = 2049
  to_port                      = 2049
  ip_protocol                  = "tcp"
}

# Mount target inbound: "allow NFS from anything in the EC2 SG"
resource "aws_vpc_security_group_ingress_rule" "mount_from_ec2" {
  security_group_id            = aws_security_group.mount_target.id
  referenced_security_group_id = aws_security_group.ec2.id
  from_port                    = 2049
  to_port                      = 2049
  ip_protocol                  = "tcp"
}
```

This is more secure than CIDR-based rules because:
- It works regardless of IP address changes (e.g., if the EC2 instance is replaced)
- It only allows traffic between resources that have the correct SG attached
- It's self-documenting — you can see the relationship between the two groups

## Mount Targets and Availability Zones

Each mount target is created in a specific subnet (and therefore a specific AZ). The Terraform config creates one mount target per default VPC subnet:

```hcl
resource "aws_s3files_mount_target" "s3files" {
  for_each = toset(data.aws_subnets.default.ids)

  file_system_id  = aws_s3files_file_system.s3files.id
  subnet_id       = each.value
  security_groups = [aws_security_group.mount_target.id]
}
```

**Important:** Your EC2 instance must be in the same AZ as at least one mount target. Since we create mount targets in all default subnets, this is automatically satisfied regardless of which subnet the EC2 lands in.

Each mount target gets its own ENI with a private IP in that subnet. When the NFS client connects, it resolves the file system ID to the mount target IP in the same AZ for optimal latency.

## HTTPS Outbound (Port 443)

The EC2 security group also allows outbound HTTPS to `0.0.0.0/0`. This is needed for:

| Service | Why |
|---------|-----|
| SSM Session Manager | EC2 connects outbound to SSM endpoints for remote access |
| S3 direct reads | The `amazon-efs-utils` client can read S3 objects directly for better performance |
| STS | IAM credential retrieval via instance metadata |
| CloudWatch | Metrics reporting from the EFS utils agent |

Without this rule, SSM access and S3 Files performance optimizations would not work.

## What Happens When You Mount

```
1. You run: sudo mount -t s3files fs-xxx:/ /mnt/s3files

2. amazon-efs-utils resolves fs-xxx to the mount target IP
   in the same AZ as the EC2 instance

3. EC2 opens TCP connection to mount target on port 2049
   → EC2 SG outbound rule allows this (referenced SG match)
   → Mount Target SG inbound rule allows this (referenced SG match)

4. NFS session is established

5. File operations (ls, cat, echo, cp) go over NFS to the mount target

6. The S3 Files service syncs changes to/from the S3 bucket
   asynchronously using the File System IAM Role
   (this is API-level, not network-level)
```

## Diagram: Full Network Path

```mermaid
graph LR
    subgraph AZ1["Availability Zone 1"]
        EC2["EC2<br/>SG: ec2-sg"]
        MT1["Mount Target<br/>SG: mount-sg<br/>ENI: 10.0.1.x"]
    end

    subgraph AZ2["Availability Zone 2"]
        MT2["Mount Target<br/>SG: mount-sg<br/>ENI: 10.0.2.x"]
    end

    FS["S3 Files<br/>File System"]
    S3["S3 Bucket"]
    SSM["SSM Endpoints"]

    EC2 -- "NFS :2049" --> MT1
    MT1 --> FS
    MT2 --> FS
    FS -- "S3 API (IAM)" --> S3
    EC2 -- "HTTPS :443" --> SSM

    style EC2 fill:#e1f5fe
    style MT1 fill:#fff3e0
    style MT2 fill:#fff3e0
    style FS fill:#f3e5f5
    style S3 fill:#e8f5e9
```
