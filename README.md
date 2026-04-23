# S3 Files ハンズオン

Amazon S3 Files のハンズオン環境を Terraform で構築するプロジェクトです。

> **参考:** [Tutorial: Getting started with S3 Files](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-getting-started.html)

## 概要

S3 Files は、S3 バケットをファイルシステムとして EC2 インスタンスにマウントできる機能です。
このプロジェクトでは、Terraform（AWS Provider v6.41+）のネイティブ S3 Files リソースを使用して、
すべてのインフラをコードで管理します。

## アーキテクチャ

![アーキテクチャ図](/docs/architecture.drawio.svg)

```mermaid
graph TB
    subgraph VPC["Default VPC"]
        subgraph AZ["Subnet (AZ-a)"]
            EC2["EC2 Instance<br/>(Amazon Linux 2023)<br/>amazon-efs-utils"]
            MT["Mount Target<br/>(ENI)"]
            EC2 -- "NFS :2049" --> MT
        end
    end

    subgraph S3Files["S3 Files"]
        FS["File System"]
        AP["Access Point<br/>(POSIX uid/gid)"]
        FS --- AP
    end

    subgraph IAM["IAM Roles"]
        EC2Role["EC2 Role<br/>- S3FilesClientFullAccess<br/>- S3 Read<br/>- SSM Managed"]
        FSRole["File System Role<br/>- S3 Read/Write<br/>- EventBridge Manage"]
    end

    S3["S3 Bucket<br/>(versioned, SSE-S3)"]

    MT --> FS
    FS -- "sync" --> S3
    EC2 -.-> EC2Role
    FS -.-> FSRole
    FSRole -.-> S3

    subgraph SG["Security Groups"]
        SGEC2["EC2 SG<br/>Outbound: NFS 2049, HTTPS 443"]
        SGMT["Mount Target SG<br/>Inbound: NFS 2049"]
    end

    EC2 -.-> SGEC2
    MT -.-> SGMT
```

## プロジェクト構成

```
.
├── iac/                    # Terraform コード
│   ├── main.tf             # リソース定義
│   ├── variables.tf        # 入力変数
│   ├── outputs.tf          # 出力値
│   ├── versions.tf         # Provider設定
│   └── terraform.tfvars.example
├── TESTING.md              # テスト手順書（日本語）
├── TESTING_en.md           # テスト手順書（英語）
├── README.md               # 本ファイル（日本語）
└── README_en.md            # 英語版README
```

### 構築されるリソース

| リソース | Terraform リソース | 説明 |
|----------|-------------------|------|
| S3 バケット | `aws_s3_bucket` | バージョニング有効・SSE-S3暗号化 |
| IAM ロール（S3 Files用） | `aws_iam_role` | `elasticfilesystem.amazonaws.com` が引き受け、バケットへの読み書きを許可 |
| IAM ロール（EC2用） | `aws_iam_role` | `AmazonS3FilesClientFullAccess` + S3読み取り + SSM接続 |
| EC2 インスタンス | `aws_instance` | Amazon Linux 2023、`amazon-efs-utils` インストール済み |
| セキュリティグループ（EC2） | `aws_security_group` | NFS(2049) アウトバウンド + HTTPS アウトバウンド |
| セキュリティグループ（マウントターゲット） | `aws_security_group` | NFS(2049) インバウンド（EC2 SGから） |
| S3 ファイルシステム | `aws_s3files_file_system` | S3 Files ファイルシステム |
| マウントターゲット | `aws_s3files_mount_target` | EC2 と同じ AZ に単一のマウントターゲットを作成 |
| アクセスポイント | `aws_s3files_access_point` | ファイルシステムへのアクセスポイント |

## 前提条件

- Terraform >= 1.5.0
- AWS Provider >= 6.41.0（S3 Files ネイティブリソース対応）
- AWS プロファイル `terraform` が設定済み
- デフォルト VPC が存在すること
- EC2 キーペアが作成済みであること

## クイックスタート

```bash
cd iac
cp terraform.tfvars.example terraform.tfvars
# terraform.tfvars を編集して user_name と key_pair_name を設定

terraform init
terraform plan
terraform apply
```

デプロイ後のテスト手順は [TESTING.md](TESTING.md) を参照してください。

## クリーンアップ

```bash
# S3 バケット内のオブジェクトを先に削除
aws s3 rm s3://<BUCKET_NAME> --recursive --profile terraform

# すべてのリソースを削除
cd iac
terraform destroy
```

## MZJ チームルール

- **タグ付け必須:** すべてのリソースに `User`（IAM Username）と `Project` タグを付与
- **命名規則:** `<Username>-<Project>-<用途>` の形式でリソース名を設定
- 詳細は [メンバーガイド](MZJ-IAM/guide-member-ja%20(1).md) を参照

## 参考リンク
1. [S3 バケットがファイルシステムとしてアクセス可能に](https://aws.amazon.com/jp/blogs/news/launching-s3-files-making-s3-buckets-accessible-as-file-systems/)
