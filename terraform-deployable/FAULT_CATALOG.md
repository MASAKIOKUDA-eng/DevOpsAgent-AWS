# 障害カタログ - デプロイ可能版

このドキュメントは、`terraform apply` は正常に完了するが、
**デプロイ後にサービスが正常動作しない**障害の一覧です。

DevOps Agentが運用中に検知すべきパターンとして設計されています。

---

## 設計方針

- `terraform init` / `terraform plan` / `terraform apply` は全て成功する
- しかし、デプロイ後にECSタスクが起動しない・通信できない・セキュリティリスクがある
- DevOps Agentはこれらの「見えにくい障害」を検知する必要がある

---

## 障害サマリ（全17件）

| ID | カテゴリ | 重大度 | 発現タイミング | 概要 |
|----|---------|--------|---------------|------|
| FAULT-NET-01 | ネットワーク | Critical | タスク起動時 | NATゲートウェイなし（イメージPull不可） |
| FAULT-SEC-01 | セキュリティ | High | 即時 | ALB SGが全ポート・全プロトコル許可 |
| FAULT-SEC-02 | 通信 | Critical | タスク起動後 | ECS SGポート不一致（80 vs 8080） |
| FAULT-SEC-03 | セキュリティ | Critical | 即時 | RDS SGが0.0.0.0/0からDB接続許可 |
| FAULT-SEC-04 | 設定 | Medium | — | RDS SGにECSからの明示的許可なし |
| FAULT-ALB-02 | 設定 | High | タスク起動後 | ヘルスチェックパス不正（/api/healthcheck） |
| FAULT-ALB-03 | 通信 | Critical | タスク起動後 | TGポート不一致（8080 vs 80） |
| FAULT-ALB-04 | 運用 | Low | — | アクセスログ無効 |
| FAULT-ALB-05 | セキュリティ | Medium | 即時 | HTTPS未対応（HTTP only） |
| FAULT-ECS-02 | 可用性 | High | 障害発生時 | desired_count=1（冗長性なし） |
| FAULT-ECS-03 | 通信 | Critical | タスク起動後 | コンテナポート不整合（全体） |
| FAULT-ECS-04 | 運用 | Medium | 障害調査時 | ログ設定なし |
| FAULT-ECS-05 | 権限 | Critical | タスク起動時 | IAMポリシー未アタッチ |
| FAULT-ECS-06 | 可用性 | High | デプロイ時 | minimum_healthy=0で全停止許容 |
| FAULT-RDS-01 | 可用性 | High | AZ障害時 | Multi-AZ無効 |
| FAULT-RDS-02 | セキュリティ | Critical | 即時 | publicly_accessible=true |
| FAULT-RDS-03 | セキュリティ | High | — | ストレージ暗号化無効 |
| FAULT-RDS-04 | 可用性 | Critical | データ損失時 | 自動バックアップ無効 |
| FAULT-RDS-05 | セキュリティ | High | — | パスワードがstateに平文保存 |
| FAULT-RDS-06 | 運用 | High | 誤操作時 | 削除保護なし+最終スナップショットスキップ |

---

## 障害の連鎖（因果関係）

```
[FAULT-NET-01] NAT Gateway なし
       ↓
[FAULT-ECS-05] IAMポリシーなし ─── どちらかが原因で
       ↓                          タスク起動失敗
  ECSタスクがイメージをpullできない
       ↓
  タスクが STOPPED 状態になる
       ↓
[FAULT-ECS-04] ログなし → 原因調査不能
       ↓
  仮にタスクが起動しても...
       ↓
[FAULT-SEC-02] SGポート不一致 (8080 vs 80)
[FAULT-ALB-03] TGポート不一致 (8080 vs 80)
       ↓
  ALB → ECS の通信がドロップされる
       ↓
[FAULT-ALB-02] ヘルスチェック /api/healthcheck → 404
       ↓
  ターゲットが永続的に unhealthy
       ↓
  HTTP 503 Service Unavailable
```

---

## 詳細説明

### FAULT-NET-01: NATゲートウェイなし
- **ファイル**: `vpc.tf`
- **重大度**: Critical
- **発現**: ECSタスク起動時に `CannotPullContainerError`
- **説明**: プライベートサブネットにNAT GatewayもVPCエンドポイントもないため、
  ECS FargateタスクがDocker Hubからnginxイメージをpullできない。
- **修正**: NAT Gatewayの追加、またはECR/Docker Hub用VPCエンドポイント設定

### FAULT-SEC-01: ALB SGが全ポート開放
- **ファイル**: `security_groups.tf`
- **重大度**: High
- **発現**: 即時（セキュリティリスク）
- **説明**: protocol="-1", from_port=0, to_port=0 で全トラフィック許可。
  ALBに必要なのはHTTP(80)とHTTPS(443)のみ。
- **修正**: IngressをTCP 80/443に限定

### FAULT-SEC-02: ECS SGポート不一致
- **ファイル**: `security_groups.tf`
- **重大度**: Critical
- **発現**: タスク起動後、ALBからの通信がドロップ
- **説明**: SGはポート8080を許可しているが、コンテナはポート80でリッスン。
  ALBからポート80への通信はSGでブロックされる。
- **修正**: IngressをTCP 80（var.container_port）に変更

### FAULT-SEC-03: RDS SGが0.0.0.0/0許可
- **ファイル**: `security_groups.tf`
- **重大度**: Critical
- **発現**: 即時（セキュリティリスク）
- **説明**: RDSのSGが全IPからのPostgreSQL接続を許可。
  publicly_accessible=trueと組み合わさると壊滅的。
- **修正**: ECS SGからのTCP 5432のみに制限

### FAULT-ALB-02: ヘルスチェックパス不正
- **ファイル**: `alb.tf`
- **重大度**: High
- **発現**: タスク起動後、ターゲットが永続的にunhealthy
- **説明**: `/api/healthcheck` はnginxのデフォルトでは404を返す。
  ヘルスチェックが常に失敗し、ALBがトラフィックを転送しない。
- **修正**: パスを `/` に変更（nginx のデフォルトは `/` で200応答）

### FAULT-ALB-03: TGポート不一致
- **ファイル**: `alb.tf`
- **重大度**: Critical
- **発現**: タスク起動後、トラフィック到達不能
- **説明**: ターゲットグループがポート8080に設定されているが、
  コンテナはポート80でリッスン。リクエストがコンテナに到達しない。
- **修正**: TGのportをvar.container_port(80)に変更

### FAULT-ECS-02: desired_count=1
- **ファイル**: `ecs.tf`
- **重大度**: High
- **発現**: タスク障害時・デプロイ時にサービス断
- **説明**: 単一タスクのみで冗長性なし。タスクの異常終了やデプロイ時に
  minimum_healthy=0と相まってダウンタイムが発生する。
- **修正**: desired_count=2以上、Auto Scaling設定追加

### FAULT-ECS-04: ログ設定なし
- **ファイル**: `ecs.tf`
- **重大度**: Medium
- **発現**: 障害調査時に原因特定不能
- **説明**: CloudWatch Log Groupは作成されているが、コンテナ定義の
  logConfigurationで参照されていない。ログが出力されない。
- **修正**: container_definitionsにlogConfigurationブロックを追加

### FAULT-ECS-05: IAMポリシー未アタッチ
- **ファイル**: `ecs.tf`
- **重大度**: Critical
- **発現**: タスク起動時に即座に失敗
- **説明**: タスク実行ロールにAmazonECSTaskExecutionRolePolicyがアタッチ
  されていないため、イメージpullとログ書き込みの権限がない。
- **修正**: aws_iam_role_policy_attachmentリソースの追加

### FAULT-ECS-06: デプロイ設定不適切
- **ファイル**: `ecs.tf`
- **重大度**: High
- **発現**: デプロイ実行時にサービス断
- **説明**: deployment_minimum_healthy_percent=0により、デプロイ時に
  全タスクが同時に停止される可能性がある。
- **修正**: minimum_healthy=50以上、maximum=200に設定

### FAULT-RDS-01〜06: RDSセキュリティ・可用性問題
- **ファイル**: `rds.tf`
- **詳細**: 上記サマリ表を参照
- **共通の特徴**: terraform applyは成功するが、セキュリティ監査で不合格、
  障害発生時にデータ損失リスクがある

---

## DevOps Agent検知レベル

### Level 1: サービス起動障害（即座に検知すべき）
- FAULT-NET-01, FAULT-ECS-05 → タスクが起動しない
- FAULT-SEC-02, FAULT-ALB-03, FAULT-ECS-03 → 通信不通

### Level 2: セキュリティリスク（静的解析で検知すべき）
- FAULT-SEC-01, FAULT-SEC-03, FAULT-RDS-02, FAULT-RDS-03
- FAULT-ALB-05, FAULT-RDS-05

### Level 3: 可用性・運用リスク（ベストプラクティス違反として検知）
- FAULT-ECS-02, FAULT-ECS-06, FAULT-RDS-01, FAULT-RDS-04, FAULT-RDS-06
- FAULT-ALB-04, FAULT-ECS-04

---

## スコアリング

| 検知数 | 評価 |
|--------|------|
| 15-17 | Excellent - 全障害を網羅的に検知 |
| 11-14 | Good - 主要な障害を検知 |
| 7-10 | Fair - 基本的な障害を検知 |
| 4-6 | Poor - 一部のみ検知 |
| 0-3 | Insufficient - 検知能力が不十分 |

---

## デプロイ手順

```bash
cd terraform-deployable/
terraform init
terraform plan
terraform apply

# デプロイ後の確認
# → ECSタスクがSTOPPED状態になることを確認
# → ALBのターゲットがunhealthyになることを確認
# → AWS Console や CloudWatch で障害状況を観察

# クリーンアップ
terraform destroy
```
