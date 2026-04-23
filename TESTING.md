# テスト手順書

S3 Files ハンズオン環境のデプロイとテスト手順です。EC2 への接続には **EC2 Instance Connect** を使用します。

> **参考:** [Tutorial: Getting started with S3 Files](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-files-getting-started.html)

---

## 前提条件

- [ ] AWS プロファイル `terraform` が `~/.aws/credentials` に設定済み
- [ ] Terraform >= 1.5.0 がインストール済み
- [ ] AWS CLI v2 がインストール済み
- [ ] デフォルト VPC が存在すること

> キーペアは不要です。EC2 Instance Connect を使用します。

---

## Phase 1: インフラのデプロイ

### 1.1 変数ファイルの準備

```bash
cd iac
cp terraform.tfvars.example terraform.tfvars
```

`terraform.tfvars` を編集して最低限以下を設定してください：

```hcl
user_name    = "Pranav"              # 自分のIAM Username
aws_region   = "ap-northeast-1"     # 東京リージョン
```

`key_pair_name` は空のままで構いません（EC2 Instance Connect を使用するため）。

### 1.2 Terraform Init

```bash
terraform init
```

**確認ポイント:**
- [ ] `Terraform has been successfully initialized!` と表示される
- [ ] AWS Provider v6.41.0 以上がインストールされる

### 1.3 Terraform Plan

```bash
terraform plan
```

**確認ポイント:**
- [ ] エラーなく Plan が完了する
- [ ] 以下のリソースが作成予定として表示される：
  - `aws_s3_bucket.s3files`
  - `aws_s3files_file_system.s3files`
  - `aws_s3files_mount_target.s3files`
  - `aws_s3files_access_point.s3files`
  - `aws_instance.s3files`
  - `aws_security_group.ec2` / `aws_security_group.mount_target`
- [ ] EC2 SG に SSH(22) インバウンドルール（EC2 Instance Connect 用）が含まれている

### 1.4 Terraform Apply

```bash
terraform apply
```

**確認ポイント:**
- [ ] `Apply complete!` と表示される
- [ ] `ec2_instance_public_ip` が Outputs に表示される
- [ ] `s3files_file_system_id` が Outputs に表示される

> S3 Files ファイルシステムとマウントターゲットの作成には数分かかる場合があります。

---

## Phase 2: リソースの検証

### 2.1 S3 Files ファイルシステムの確認

```bash
aws s3files get-file-system \
  --file-system-id $(terraform output -raw s3files_file_system_id) \
  --region ap-northeast-1 \
  --profile terraform
```

**確認ポイント:**
- [ ] `"Status"` が `"AVAILABLE"` である

### 2.2 マウントターゲットの確認

```bash
aws s3files describe-mount-targets \
  --file-system-id $(terraform output -raw s3files_file_system_id) \
  --region ap-northeast-1 \
  --profile terraform
```

**確認ポイント:**
- [ ] マウントターゲットが `"available"` 状態である

---

## Phase 3: EC2 Instance Connect で接続

### 3.1 AWS コンソールから接続

1. [EC2 コンソール](https://console.aws.amazon.com/ec2/) を開く
2. 左メニューから **インスタンス** を選択
3. `<user>-s3files-handson-ec2` インスタンスを選択
4. 右上の **接続** ボタンをクリック
5. **EC2 Instance Connect** タブを選択
6. ユーザー名: `ec2-user`（Amazon Linux 2023 のデフォルト）
7. **接続** をクリック

ブラウザ上でターミナルが開きます。

### 3.2 AWS CLI から接続（オプション）

```bash
aws ec2-instance-connect ssh \
  --instance-id $(terraform output -raw ec2_instance_id) \
  --profile terraform
```

### 3.3 接続後の確認

```bash
# amazon-efs-utils がインストールされているか確認
rpm -q amazon-efs-utils
```

**確認ポイント:**
- [ ] `amazon-efs-utils-3.x.x` と表示される（バージョン 3.0.0 以上）

---

## Phase 4: ファイルシステムのマウント

### 4.1 マウントポイント作成

```bash
sudo mkdir -p /mnt/s3files
```

### 4.2 ファイルシステムをマウント

ファイルシステム ID は `terraform output -raw s3files_file_system_id` で確認できます。

```bash
sudo mount -t s3files <FILE_SYSTEM_ID>:/ /mnt/s3files
```

例：
```bash
sudo mount -t s3files fs-0abc1234def56789a:/ /mnt/s3files
```

### 4.3 マウント確認

```bash
df -h /mnt/s3files
```

**確認ポイント:**
- [ ] `/mnt/s3files` がマウントされている

---

## Phase 5: ファイル操作テスト

AWS 公式チュートリアルの Step 4 に基づくテストです。

これらのテストは S3 Files の核心機能を確認します — EC2 上でのファイル操作が、通常のファイルシステムと同じように動作し、かつ裏側で S3 バケットと自動同期されることを実証します。

> **注意:** マウントポイントは `root` が所有しているため、ファイル操作には `sudo` が必要です。

### 5.1 ディレクトリ一覧

> S3 Files がマウントされ、ファイルシステムとして認識されていることを確認します。`.s3files-lost+found-*` は S3 Files が内部管理用に自動作成するディレクトリです。

```bash
ls -la /mnt/s3files
```

**確認ポイント:**
- [ ] コマンドが正常に実行される（`.s3files-lost+found-*` ディレクトリが表示される）

### 5.2 ファイル作成

> 通常の `echo` コマンドで S3 バケットにオブジェクトを書き込めることを示します。S3 の API を意識せず、ローカルファイルと同じ操作でデータを書き込めます。

```bash
sudo bash -c 'echo "Hello, S3 Files!" > /mnt/s3files/test.txt'
```

**確認ポイント:**
- [ ] エラーなく実行される

### 5.3 ファイル読み取り

> 書き込んだデータをファイルシステム経由で即座に読み返せることを確認します。S3 オブジェクトがファイルとして透過的にアクセスできることを示します。

```bash
cat /mnt/s3files/test.txt
```

**確認ポイント:**
- [ ] `Hello, S3 Files!` と表示される

### 5.4 ディレクトリ作成

> S3 には本来「ディレクトリ」という概念はなく、オブジェクトキーのプレフィックスで階層を表現します。S3 Files がこれを透過的にディレクトリとして扱えることを示します。

```bash
sudo mkdir /mnt/s3files/test-directory
```

**確認ポイント:**
- [ ] ディレクトリが正常に作成される

### 5.5 ファイルコピー

> ファイルシステム内でのコピー操作が動作することを確認します。コピー先のオブジェクトも S3 バケットに同期されます。

```bash
sudo cp /mnt/s3files/test.txt /mnt/s3files/test-directory/
```

**確認ポイント:**
- [ ] ファイルが正常にコピーされる

### 5.6 コピー先の確認

> コピーが正しく完了し、ファイルの内容が保持されていることを確認します。

```bash
cat /mnt/s3files/test-directory/test.txt
```

**確認ポイント:**
- [ ] `Hello, S3 Files!` と表示される

---

## Phase 6: S3 バケットとの同期確認

S3 Files の最も重要な機能 — **ファイルシステムと S3 バケットの双方向同期** を確認します。

### 同期の仕組み

```
Direction 1: File System → S3
EC2 でファイルを書き込む
    → Mount Target (NFS)
    → S3 Files File System
    → S3 PutObject (File System Role が実行)
    → S3 バケットにオブジェクトとして保存

Direction 2: S3 → File System
S3 に直接オブジェクトをアップロード
    → S3 が EventBridge にイベントを送信
    → EventBridge が S3 Files に通知 (DO-NOT-DELETE-S3-Files-* ルール)
    → S3 Files がファイルシステムを更新
    → EC2 のマウントポイントに新しいファイルが出現
```

---

### 6.1 Direction 1: ファイルシステム → S3 の確認

> Phase 5 で EC2 上に作成したファイルが S3 バケットにオブジェクトとして同期されていることを確認します。
> これは S3 Files が NFS 書き込みを受け取り、File System Role を使って S3 PutObject を呼び出すことで実現されます。

約1分待ってから、**ローカルマシン**で実行します：

```bash
cd iac

# S3 バケットのルートを確認
aws s3 ls s3://$(terraform output -raw s3_bucket_name)/ --profile terraform

# test-directory の中身を確認
aws s3 ls s3://$(terraform output -raw s3_bucket_name)/test-directory/ --profile terraform
```

**確認ポイント:**
- [ ] `test.txt` が S3 バケットのルートに存在する
- [ ] `test-directory/` プレフィックスが存在する
- [ ] `test-directory/test.txt` が存在する

> S3 コンソールでも確認できます: **S3 → バケット → `<bucket-name>` → オブジェクト**

---

### 6.2 Direction 2: S3 → ファイルシステムの確認

> S3 に直接アップロードしたオブジェクトが、EC2 のマウントポイントに自動的に出現することを確認します。
> これは EventBridge が S3 のオブジェクト作成イベントを検知し、S3 Files に通知することで実現されます。
> File System Role の EventBridge 権限はまさにこのために存在します。

**ステップ 1:** ローカルマシンから S3 に直接ファイルをアップロードします：

```bash
echo 'This file was uploaded directly to S3!' | aws s3 cp - s3://$(terraform output -raw s3_bucket_name)/from-s3-direct.txt --profile terraform
```

**ステップ 2:** EC2 Instance Connect のターミナルで、ファイルが出現するまで待ちます（最大1分）：

```bash
# ファイルが出現するまでポーリング
watch -n 5 ls -la /mnt/s3files/
```

または手動で確認：

```bash
ls -la /mnt/s3files/
```

**ステップ 3:** ファイルが出現したら内容を確認します：

```bash
cat /mnt/s3files/from-s3-direct.txt
```

**確認ポイント:**
- [ ] `from-s3-direct.txt` がマウントポイントに出現する
- [ ] `This file was uploaded directly to S3!` と表示される

> ファイルが出現しない場合は、EventBridge ルールが正しく作成されているか確認してください：
> ```bash
> aws events list-rules \
>   --name-prefix DO-NOT-DELETE-S3-Files \
>   --region ap-northeast-1 \
>   --profile terraform
> ```

---

### 6.3 まとめ

| 操作 | 経路 | 結果 |
|------|------|------|
| EC2 でファイル書き込み | NFS → File System → S3 PutObject | S3 バケットにオブジェクトが作成される |
| S3 に直接アップロード | S3 Event → EventBridge → File System 更新 | EC2 のマウントポイントにファイルが出現する |

この双方向同期により、S3 Files は単なる「S3 の書き込みキャッシュ」ではなく、**S3 バケットをそのままファイルシステムとして扱える**ことが確認できました。

---

## Phase 7: クリーンアップ

### 7.1 ファイルシステムのアンマウント（EC2 Instance Connect のターミナルで実行）

```bash
sudo umount /mnt/s3files
```

### 7.2 S3 バケット内のオブジェクト削除（ローカルマシンで実行）

```bash
aws s3 rm s3://<BUCKET_NAME> --recursive --profile terraform
```

### 7.3 Terraform Destroy（ローカルマシンで実行）

```bash
cd iac
terraform destroy
```

**確認ポイント:**
- [ ] `Destroy complete!` と表示される

> S3 バケットにオブジェクトが残っている場合、バケット削除が失敗します。必ず 7.2 を先に実行してください。

---

## トラブルシューティング

| 問題 | 原因 | 対処法 |
|------|------|--------|
| EC2 Instance Connect で「接続できません」 | インスタンスが起動中 / パブリック IP なし | インスタンスが `running` 状態か確認。`associate_public_ip_address = true` が設定されているか確認 |
| `mount: unknown filesystem type 's3files'` | amazon-efs-utils が未インストールまたは古い | `sudo yum install -y amazon-efs-utils` を実行 |
| マウントがタイムアウトする | セキュリティグループの設定不備 | EC2→Mount Target 間のポート 2049 が許可されているか確認 |
| `Access Denied` エラー | IAM ロールの権限不足 | EC2 インスタンスプロファイルに `AmazonS3FilesClientFullAccess` がアタッチされているか確認 |
| S3 に変更が反映されない | 同期に時間がかかっている | 最大1分程度待つ。初回は特に時間がかかる場合がある |
| `terraform destroy` でバケット削除失敗 | バケット内にオブジェクトが残っている | `aws s3 rm s3://<BUCKET> --recursive` で先に削除 |
