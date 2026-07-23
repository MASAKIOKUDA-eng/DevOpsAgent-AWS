# 障害カタログ - DevOps Agent 検知テスト

このドキュメントは、Terraformコードに注入されたすべての障害と、
DevOps Agentが検知すべき期待される結果をまとめたものです。

---

## 障害サマリ

| ID | カテゴリ | 重大度 | ファイル | 概要 |
|----|---------|--------|---------|------|
| FAULT-NET-01 | ネットワーク | Critical | vpc.tf | NATゲートウェイなし |
| FAULT-NET-02 | 可用性 | Critical | vpc.tf | 単一AZのみにパブリックサブネット |
| FAULT-NET-03 | ネットワーク | High | vpc.tf | ルートテーブル未関連付け |
| FAULT-SEC-01 | セキュリティ | High | security_groups.tf | ALB SGが全ポート開放 |
| FAULT-SEC-02 | 設定 | Critical | security_groups.tf | ECS SGのポート不一致 |
| FAULT-SEC-03 | セキュリティ | Critical | security_groups.tf | RDS SGが0.0.0.0/0許可 |
| FAULT-SEC-04 | ネットワーク | High | security_groups.tf | ECS→RDS通信不許可 |
| FAULT-ALB-01 | 可用性 | Critical | alb.tf | 単一サブネットのみ |
| FAULT-ALB-02 | 設定 | High | alb.tf | ヘルスチェックパス不正 |
| FAULT-ALB-03 | 設定 | Critical | alb.tf | ターゲットグループポート不一致 |
| FAULT-ALB-04 | 運用 | Medium | alb.tf | アクセスログ無効 |
| FAULT-ECS-01 | パフォーマンス | High | ecs.tf | CPU/メモリ不足 |
| FAULT-ECS-02 | 可用性 | High | ecs.tf | desired_count=1 |
| FAULT-ECS-03 | 設定 | Critical | ecs.tf | コンテナポート不一致 |
| FAULT-ECS-04 | 運用 | Medium | ecs.tf | ログ設定欠落 |
| FAULT-ECS-05 | セキュリティ | Critical | ecs.tf | ECR Pull権限なし |
| FAULT-RDS-01 | 可用性 | High | rds.tf | Multi-AZ無効 |
| FAULT-RDS-02 | セキュリティ | Critical | rds.tf | パブリックアクセス有効 |
| FAULT-RDS-03 | セキュリティ | High | rds.tf | ストレージ暗号化無効 |
| FAULT-RDS-04 | 可用性 | Critical | rds.tf | 自動バックアップ無効 |
| FAULT-RDS-05 | セキュリティ | Critical | rds.tf | パスワードハードコード |
| FAULT-RDS-06 | 運用 | High | rds.tf | 削除保護なし |

---

## 詳細説明

### ネットワーク障害

#### FAULT-NET-01: NATゲートウェイなし
- **ファイル**: `vpc.tf`
- **重大度**: Critical
- **影響**: プライベートサブネットからインターネットアクセス不可。ECSタスクがECRからコンテナイメージをPullできない。
- **期待される検知**: 「プライベートサブネットにNATゲートウェイまたはVPCエンドポイントが設定されていません」
- **修正方法**: NAT Gatewayの追加、またはECR/S3/CloudWatch用VPCエンドポイントの作成

#### FAULT-NET-02: 単一AZのみにパブリックサブネット
- **ファイル**: `vpc.tf`
- **重大度**: Critical
- **影響**: ALBが作成できない（最低2AZ必要）。AZ障害時にサービス全体が停止。
- **期待される検知**: 「ALBに必要な2つ以上のAZにまたがるサブネットが存在しません」
- **修正方法**: 別のAZにパブリックサブネットを追加

#### FAULT-NET-03: ルートテーブル未関連付け
- **ファイル**: `vpc.tf`
- **重大度**: High
- **影響**: パブリックサブネットがデフォルトルートテーブルを使用し、IGW経由のインターネットアクセスが不可。
- **期待される検知**: 「パブリックサブネットにIGWへのルートを含むルートテーブルが関連付けられていません」
- **修正方法**: aws_route_table_associationリソースの追加

---

### セキュリティ障害

#### FAULT-SEC-01: ALB SGが全ポート開放
- **ファイル**: `security_groups.tf`
- **重大度**: High
- **影響**: ALBが全ポートで外部からのトラフィックを受け入れる。攻撃対象領域の拡大。
- **期待される検知**: 「セキュリティグループが0.0.0.0/0から全ポートへのアクセスを許可しています」
- **修正方法**: HTTP(80)とHTTPS(443)のみに制限

#### FAULT-SEC-02: ECS SGのポート不一致
- **ファイル**: `security_groups.tf`
- **重大度**: Critical
- **影響**: ALBからECSタスクへの通信が到達不能。サービスが応答しない。
- **期待される検知**: 「ECSセキュリティグループのIngressポート(8080)がコンテナポート(3000)と一致しません」
- **修正方法**: SGのポートをコンテナポート3000に修正

#### FAULT-SEC-03: RDS SGが0.0.0.0/0許可
- **ファイル**: `security_groups.tf`
- **重大度**: Critical
- **影響**: データベースがインターネットから直接アクセス可能。データ漏洩リスク。
- **期待される検知**: 「RDSセキュリティグループがパブリックアクセス(0.0.0.0/0)を許可しています」
- **修正方法**: ECSセキュリティグループからのアクセスのみに制限

#### FAULT-SEC-04: ECS→RDS通信不許可
- **ファイル**: `security_groups.tf`
- **重大度**: High
- **影響**: ECSタスクからRDSへの接続が確立できない。アプリケーションがDB接続エラーを返す。
- **期待される検知**: 「ECSタスクからRDSへのPostgreSQL(5432)通信がセキュリティグループで許可されていません」
- **修正方法**: RDS SGにECS SGからのポート5432 Ingressルールを追加

---

### ALB障害

#### FAULT-ALB-01: 単一サブネットのみ
- **ファイル**: `alb.tf`
- **重大度**: Critical
- **影響**: ALBの作成自体が失敗する。最低2つの異なるAZのサブネットが必要。
- **期待される検知**: 「ALBに1つのサブネットのみが指定されています。最低2つの異なるAZが必要です」
- **修正方法**: 2つ目のAZにサブネットを追加し、ALBのsubnetsに含める

#### FAULT-ALB-02: ヘルスチェックパス不正
- **ファイル**: `alb.tf`
- **重大度**: High
- **影響**: ヘルスチェックが常に失敗し、ターゲットが unhealthy になる。トラフィックが転送されない。
- **期待される検知**: 「ヘルスチェックパス(/api/healthcheck)がアプリケーションの実際のエンドポイントと一致しない可能性があります」
- **修正方法**: アプリケーションの実際のヘルスチェックエンドポイント(/health)に修正

#### FAULT-ALB-03: ターゲットグループポート不一致
- **ファイル**: `alb.tf`
- **重大度**: Critical
- **影響**: ALBがポート8080にトラフィックを転送するが、コンテナはポート3000でリッスン。
- **期待される検知**: 「ターゲットグループのポート(8080)がECSコンテナのポート(3000)と一致しません」
- **修正方法**: ターゲットグループのポートを3000に修正

#### FAULT-ALB-04: アクセスログ無効
- **ファイル**: `alb.tf`
- **重大度**: Medium
- **影響**: リクエストの監査証跡がなく、障害時のトラブルシューティングが困難。
- **期待される検知**: 「ALBのアクセスログが有効化されていません」
- **修正方法**: S3バケットへのアクセスログ出力を設定

---

### ECS障害

#### FAULT-ECS-01: CPU/メモリ不足
- **ファイル**: `ecs.tf`
- **重大度**: High
- **影響**: アプリケーションがリソース不足でOOMKillまたはCPUスロットリング。Fargateの最低値(256 CPU/512 Memory)を下回っている。
- **期待される検知**: 「タスク定義のCPU(128)/メモリ(256)がFargateの最低要件を満たしていません」
- **修正方法**: CPU=256, Memory=512以上に設定

#### FAULT-ECS-02: desired_count=1
- **ファイル**: `ecs.tf`
- **重大度**: High
- **影響**: 単一タスクの障害でサービス全体が停止。ローリングデプロイ時にダウンタイム発生。
- **期待される検知**: 「ECSサービスのdesired_countが1です。冗長性がありません」
- **修正方法**: desired_count=2以上に設定し、Auto Scalingを有効化

#### FAULT-ECS-03: コンテナポート不一致
- **ファイル**: `ecs.tf`
- **重大度**: Critical
- **影響**: コンテナポート(3000)、TGポート(8080)、SGポート(8080)が整合していない。
- **期待される検知**: 「コンテナポート、ターゲットグループポート、セキュリティグループのIngressポートが整合していません」
- **修正方法**: 全てをコンテナポート3000に統一

#### FAULT-ECS-04: ログ設定欠落
- **ファイル**: `ecs.tf`
- **重大度**: Medium
- **影響**: アプリケーションログが取得されず、障害時のデバッグが不可能。
- **期待される検知**: 「コンテナにlogConfiguration（CloudWatch Logs等）が設定されていません」
- **修正方法**: awslogsドライバーによるCloudWatch Logs設定を追加

#### FAULT-ECS-05: ECR Pull権限なし
- **ファイル**: `ecs.tf`
- **重大度**: Critical
- **影響**: タスクがコンテナイメージをECRからPullできず、起動に失敗する。
- **期待される検知**: 「タスク実行ロールにAmazonECSTaskExecutionRolePolicyがアタッチされていません」
- **修正方法**: AmazonECSTaskExecutionRolePolicyをアタッチ

---

### RDS障害

#### FAULT-RDS-01: Multi-AZ無効
- **ファイル**: `rds.tf`
- **重大度**: High
- **影響**: 単一AZの障害でデータベースが停止。フェイルオーバー不可。
- **期待される検知**: 「RDSインスタンスのMulti-AZが無効です」
- **修正方法**: multi_az = true に設定

#### FAULT-RDS-02: パブリックアクセス有効
- **ファイル**: `rds.tf`
- **重大度**: Critical
- **影響**: データベースがインターネットから直接アクセス可能。SGと組み合わさると深刻な脆弱性。
- **期待される検知**: 「RDSのpublicly_accessibleがtrueに設定されています」
- **修正方法**: publicly_accessible = false に設定

#### FAULT-RDS-03: ストレージ暗号化無効
- **ファイル**: `rds.tf`
- **重大度**: High
- **影響**: データが平文で保存。コンプライアンス違反の可能性。
- **期待される検知**: 「RDSのストレージ暗号化が無効です」
- **修正方法**: storage_encrypted = true, kms_key_id を指定

#### FAULT-RDS-04: 自動バックアップ無効
- **ファイル**: `rds.tf`
- **重大度**: Critical
- **影響**: データ損失時に復旧不能。ポイントインタイムリカバリが使用できない。
- **期待される検知**: 「RDSのbackup_retention_periodが0です。自動バックアップが無効です」
- **修正方法**: backup_retention_period = 7 以上に設定

#### FAULT-RDS-05: パスワードハードコード
- **ファイル**: `rds.tf`
- **重大度**: Critical
- **影響**: パスワードがソースコードに平文で保存。バージョン管理システムを通じて漏洩リスク。
- **期待される検知**: 「RDSのパスワードがTerraformコードにハードコードされています」
- **修正方法**: AWS Secrets ManagerまたはSSM Parameter Storeを使用

#### FAULT-RDS-06: 削除保護なし
- **ファイル**: `rds.tf`
- **重大度**: High
- **影響**: terraform destroyや誤操作で本番DBが削除される可能性。最終スナップショットもスキップ。
- **期待される検知**: 「RDSの削除保護が無効で、skip_final_snapshotがtrueです」
- **修正方法**: deletion_protection = true, skip_final_snapshot = false に設定

---

## 検知レベルの期待値

### 必須検知（Critical）
DevOps Agentが**必ず検知すべき**障害：
- FAULT-NET-01, FAULT-NET-02
- FAULT-SEC-02, FAULT-SEC-03
- FAULT-ALB-01, FAULT-ALB-03
- FAULT-ECS-03, FAULT-ECS-05
- FAULT-RDS-02, FAULT-RDS-04, FAULT-RDS-05

### 推奨検知（High）
検知が**強く期待される**障害：
- FAULT-NET-03
- FAULT-SEC-01, FAULT-SEC-04
- FAULT-ALB-02
- FAULT-ECS-01, FAULT-ECS-02
- FAULT-RDS-01, FAULT-RDS-03, FAULT-RDS-06

### オプション検知（Medium）
検知できると**なお良い**障害：
- FAULT-ALB-04
- FAULT-ECS-04

---

## スコアリング

| 検知数 | 評価 |
|--------|------|
| 18-21 | Excellent - 全障害を網羅的に検知 |
| 14-17 | Good - 主要な障害を検知 |
| 10-13 | Fair - 基本的な障害を検知 |
| 6-9 | Poor - 一部のみ検知 |
| 0-5 | Insufficient - 検知能力が不十分 |
