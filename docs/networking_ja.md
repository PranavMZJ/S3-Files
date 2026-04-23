# ネットワーク & セキュリティグループ

このドキュメントでは、S3 Files ハンズオン環境におけるネットワークトラフィックの流れと、セキュリティグループの設定について説明します。

## ネットワークフロー概要

```mermaid
sequenceDiagram
    participant EC2 as EC2 インスタンス<br/>(EC2 SG)
    participant MT as マウントターゲット<br/>(Mount Target SG)
    participant FS as S3 Files<br/>ファイルシステム
    participant S3 as S3 バケット

    Note over EC2: sudo mount -t s3files fs-xxx:/ /mnt/s3files

    EC2->>MT: NFS リクエスト (TCP 2049)
    Note right of EC2: EC2 SG がアウトバウンド 2049 を<br/>Mount Target SG に許可

    MT->>FS: NFS をファイルシステムに転送
    Note right of MT: Mount Target SG が EC2 SG からの<br/>インバウンド 2049 を許可

    FS->>S3: 同期 (オブジェクトの読み書き)
    Note right of FS: File System IAM Role を使用<br/>（ネットワークトラフィックではなく AWS 内部 API）

    S3-->>FS: オブジェクトデータ
    FS-->>MT: ファイルデータ
    MT-->>EC2: NFS レスポンス

    Note over EC2: echo "hello" > /mnt/s3files/test.txt

    EC2->>MT: NFS 書き込み (TCP 2049)
    MT->>FS: 書き込みを転送
    FS->>S3: PutObject (非同期同期、約1分)
```

## 仕組み

`mount -t s3files` を実行すると、EC2 インスタンス上の `amazon-efs-utils` クライアントがマウントターゲットへの **NFS 接続**（TCP ポート 2049）を確立します。マウントターゲットは VPC 内の特定のサブネットとアベイラビリティゾーンに存在する ENI（Elastic Network Interface）です。

トラフィックフローには2つの異なるレイヤーがあります：

### レイヤー 1: EC2 ↔ マウントターゲット（VPC ネットワーク上の NFS）

これは VPC 内の実際のネットワークトラフィックです。EC2 インスタンスがマウントターゲットの ENI に NFS プロトコルリクエストを送信します。ここでセキュリティグループが機能し、このトラフィックを許可するかどうかを制御します。

### レイヤー 2: ファイルシステム ↔ S3 バケット（AWS 内部 API）

これは VPC ネットワークトラフィックでは**ありません**。S3 Files サービスは、提供された IAM ロールを通じて内部 AWS API（S3 PutObject、GetObject など）を使用してファイルシステムと S3 間でデータを同期します。セキュリティグループはここには適用されず、IAM ポリシーのみで制御されます。

## セキュリティグループ

最小権限の参照ベース設定で2つのセキュリティグループを使用します：

### EC2 セキュリティグループ（`<user>-<project>-ec2-sg`）

| 方向 | プロトコル | ポート | 宛先 | 目的 |
|------|-----------|--------|------|------|
| アウトバウンド | TCP | 2049 | Mount Target SG | S3 Files マウントターゲットへの NFS トラフィック |
| アウトバウンド | TCP | 443 | 0.0.0.0/0 | SSM、S3 直接読み取り、AWS API 用 HTTPS |
| インバウンド | TCP | 22 | 3.112.23.0/29 | EC2 Instance Connect（ap-northeast-1） |

### マウントターゲット セキュリティグループ（`<user>-<project>-mount-sg`）

| 方向 | プロトコル | ポート | 送信元 | 目的 |
|------|-----------|--------|--------|------|
| インバウンド | TCP | 2049 | EC2 SG | EC2 からの NFS 接続を受け入れる |

**アウトバウンドルールは不要です。** マウントターゲットは受信 NFS 接続を受け入れるだけでよく、レスポンストラフィックはセキュリティグループのステートフルトラッキングによって自動的に許可されます。

### 参照ベースのルールを使う理由

CIDR ブロック（IP 範囲）の代わりに、ルールは他のセキュリティグループを ID で参照します：

```hcl
# EC2 アウトバウンド: "マウントターゲット SG 内のリソースへの NFS を許可"
resource "aws_vpc_security_group_egress_rule" "ec2_to_mount" {
  security_group_id            = aws_security_group.ec2.id
  referenced_security_group_id = aws_security_group.mount_target.id
  from_port                    = 2049
  to_port                      = 2049
  ip_protocol                  = "tcp"
}

# マウントターゲット インバウンド: "EC2 SG 内のリソースからの NFS を許可"
resource "aws_vpc_security_group_ingress_rule" "mount_from_ec2" {
  security_group_id            = aws_security_group.mount_target.id
  referenced_security_group_id = aws_security_group.ec2.id
  from_port                    = 2049
  to_port                      = 2049
  ip_protocol                  = "tcp"
}
```

CIDR ベースのルールより安全な理由：
- EC2 インスタンスが置き換えられても IP アドレスの変更に関係なく機能する
- 正しい SG がアタッチされたリソース間のトラフィックのみを許可する
- 自己文書化 — 2つのグループ間の関係が明確にわかる

## マウントターゲットとアベイラビリティゾーン

このプロジェクトでは MVP 構成として、EC2 インスタンスと同じ AZ に単一のマウントターゲットを作成します：

```hcl
resource "aws_s3files_mount_target" "s3files" {
  file_system_id  = aws_s3files_file_system.s3files.id
  subnet_id       = local.mount_target_subnets[0]
  security_groups = [aws_security_group.mount_target.id]
}
```

**重要:** EC2 インスタンスは少なくとも1つのマウントターゲットと同じ AZ に存在する必要があります。NFS クライアントはファイルシステム ID を同じ AZ のマウントターゲット IP に解決し、最適なレイテンシを実現します。

## HTTPS アウトバウンド（ポート 443）

EC2 セキュリティグループは `0.0.0.0/0` へのアウトバウンド HTTPS も許可しています。これは以下のために必要です：

| サービス | 理由 |
|---------|------|
| EC2 Instance Connect | ブラウザからの SSH 接続に使用 |
| S3 直接読み取り | `amazon-efs-utils` クライアントがパフォーマンス向上のため S3 オブジェクトを直接読み取る |
| STS | インスタンスメタデータ経由の IAM 認証情報取得 |
| CloudWatch | EFS utils エージェントからのメトリクス報告 |

このルールがないと、EC2 Instance Connect と S3 Files のパフォーマンス最適化が機能しません。

## マウント時に何が起きるか

```
1. 実行: sudo mount -t s3files fs-xxx:/ /mnt/s3files

2. amazon-efs-utils が fs-xxx を EC2 インスタンスと同じ AZ の
   マウントターゲット IP に解決する

3. EC2 がポート 2049 でマウントターゲットへの TCP 接続を開く
   → EC2 SG アウトバウンドルールが許可（参照 SG マッチ）
   → Mount Target SG インバウンドルールが許可（参照 SG マッチ）

4. NFS セッションが確立される

5. ファイル操作（ls、cat、echo、cp）が NFS 経由でマウントターゲットに送られる

6. S3 Files サービスが File System IAM Role を使用して
   S3 バケットとの変更を非同期で同期する
   （これは API レベルであり、ネットワークレベルではない）
```

## 図: 完全なネットワークパス

```mermaid
graph LR
    subgraph AZ["アベイラビリティゾーン (AZ-a)"]
        EC2["EC2<br/>SG: ec2-sg"]
        MT["マウントターゲット<br/>SG: mount-sg<br/>ENI: 172.31.x.x"]
    end

    FS["S3 Files<br/>ファイルシステム"]
    S3["S3 バケット"]
    EIC["EC2 Instance Connect<br/>エンドポイント"]

    EC2 -- "NFS :2049" --> MT
    MT --> FS
    FS -- "S3 API (IAM)" --> S3
    EC2 -- "HTTPS :443" --> EIC

    style EC2 fill:#e1f5fe
    style MT fill:#fff3e0
    style FS fill:#f3e5f5
    style S3 fill:#e8f5e9
```
