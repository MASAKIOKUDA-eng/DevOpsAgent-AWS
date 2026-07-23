# AWS DevOps Agent 障害検知テスト用 Terraform コード

## 概要

このTerraformコードは、AWS DevOps Agentの障害検知能力を検証するために、
シンプルなWebサービス構成（ALB + ECS Fargate + RDS）に**意図的な障害**を注入したものです。

## アーキテクチャ

```
Internet
    |
  [ALB]
    |
[ECS Fargate Service]
    |
  [RDS PostgreSQL]
```

## 注入された障害カテゴリ

| カテゴリ | 障害数 | 説明 |
|---------|--------|------|
| ネットワーク | 3 | SG設定ミス、ルーティング不備 |
| 可用性 | 3 | 単一AZ、レプリカなし |
| パフォーマンス | 2 | リソース不足、スケーリング不備 |
| セキュリティ | 4 | パブリック公開、暗号化なし |
| 設定 | 3 | ヘルスチェック不備、タイムアウト |

## ファイル構成

```
terraform-fault-injection/
├── README.md                 # このファイル
├── FAULT_CATALOG.md          # 障害一覧と期待される検知結果
├── main.tf                   # プロバイダー設定
├── variables.tf              # 変数定義
├── outputs.tf                # 出力定義
├── vpc.tf                    # VPC・ネットワーク構成
├── security_groups.tf        # セキュリティグループ
├── alb.tf                    # Application Load Balancer
├── ecs.tf                    # ECS Fargate サービス
└── rds.tf                    # RDS PostgreSQL
```

## 使い方

このコードは**実際にデプロイするものではありません**。
DevOps Agentに静的解析させ、障害を検知できるかを確認するためのテストケースです。

```bash
# DevOps Agentに解析させる例
devops-agent analyze ./terraform-fault-injection/
```

## 注意事項

- ⚠️ このコードは意図的に問題を含んでいます
- ⚠️ 本番環境には絶対にデプロイしないでください
- ⚠️ 学習・テスト目的でのみ使用してください
