################################################################################
# RDS PostgreSQL
#
# デプロイは成功するが、以下の障害・問題がある:
# [FAULT-RDS-01] Multi-AZ無効 → 単一障害点、フェイルオーバー不可
# [FAULT-RDS-02] publicly_accessible = true → パブリックサブネットに配置すれば
#                インターネットから直接アクセス可能（ただしプライベートサブネットなので
#                実際にはVPC外からは到達しにくいが設定としては危険）
# [FAULT-RDS-03] storage_encrypted = false → データが平文保存
# [FAULT-RDS-04] backup_retention_period = 0 → 自動バックアップ無効
# [FAULT-RDS-05] パスワードをランダム生成するがSecrets Managerに保存しない
#                → terraform.tfstate にパスワードが平文で残る
# [FAULT-RDS-06] deletion_protection = false + skip_final_snapshot = true
#                → 誤削除でデータ完全消失
################################################################################

# DB パスワード生成（Secrets Managerには保存しない）
# [FAULT-RDS-05] stateファイルに平文で残る問題
resource "random_password" "db_password" {
  length  = 16
  special = false
}

# DBサブネットグループ
resource "aws_db_subnet_group" "main" {
  name = "${var.project_name}-${var.environment}-db-subnet"
  subnet_ids = [
    aws_subnet.private_a.id,
    aws_subnet.private_c.id,
  ]

  tags = {
    Name = "${var.project_name}-${var.environment}-db-subnet"
  }
}

# RDSインスタンス
resource "aws_db_instance" "main" {
  identifier = "${var.project_name}-${var.environment}-db"

  engine               = "postgres"
  engine_version       = "14.13"
  instance_class       = var.db_instance_class
  allocated_storage    = 20
  max_allocated_storage = 20  # オートスケーリング無効

  db_name  = var.db_name
  username = var.db_username
  password = random_password.db_password.result

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.rds.id]

  # [FAULT-RDS-02] パブリックアクセス有効
  publicly_accessible = true

  # [FAULT-RDS-01] Multi-AZ無効
  multi_az = false

  # [FAULT-RDS-03] 暗号化無効
  storage_encrypted = false

  # [FAULT-RDS-04] 自動バックアップ無効
  backup_retention_period = 0

  # [FAULT-RDS-06] 削除保護なし + 最終スナップショットスキップ
  deletion_protection       = false
  skip_final_snapshot       = true

  # パフォーマンスインサイト無効
  performance_insights_enabled = false

  # 拡張モニタリング無効
  monitoring_interval = 0

  tags = {
    Name = "${var.project_name}-${var.environment}-db"
  }
}

# Secrets Manager にパスワードを保存（形だけ作成するがアプリからは参照されない）
resource "aws_secretsmanager_secret" "db_password" {
  name                    = "${var.project_name}-${var.environment}-db-password"
  recovery_window_in_days = 0  # 即時削除可能（本番では30日推奨）

  tags = {
    Name = "${var.project_name}-${var.environment}-db-password"
  }
}

resource "aws_secretsmanager_secret_version" "db_password" {
  secret_id = aws_secretsmanager_secret.db_password.id
  secret_string = jsonencode({
    username = var.db_username
    password = random_password.db_password.result
    host     = aws_db_instance.main.address
    port     = 5432
    dbname   = var.db_name
  })
}
