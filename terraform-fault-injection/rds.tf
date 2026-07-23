################################################################################
# RDS PostgreSQL
#
# 注入された障害:
# [FAULT-RDS-01] Multi-AZ無効 - 単一障害点
# [FAULT-RDS-02] パブリックアクセス有効 - インターネットからDB直接アクセス可能
# [FAULT-RDS-03] 暗号化無効 - データが平文で保存
# [FAULT-RDS-04] 自動バックアップ無効 - データ復旧不能
# [FAULT-RDS-05] パスワードがハードコード - セキュリティリスク
# [FAULT-RDS-06] 削除保護なし & 最終スナップショットスキップ
################################################################################

# DBサブネットグループ
resource "aws_db_subnet_group" "main" {
  name = "${var.project_name}-db-subnet-group"
  subnet_ids = [
    aws_subnet.private_a.id,
    aws_subnet.private_c.id,
  ]

  tags = {
    Name = "${var.project_name}-db-subnet-group"
  }
}

# RDSインスタンス
resource "aws_db_instance" "main" {
  identifier = "${var.project_name}-db"

  # エンジン設定
  engine               = "postgres"
  engine_version       = "14.9"
  instance_class       = "db.t3.micro"  # 本番には不十分なスペック
  allocated_storage    = 20
  max_allocated_storage = 20  # オートスケーリング無効

  # データベース設定
  db_name  = "myapp"
  username = "admin"

  # [FAULT-RDS-05] パスワードがTerraformコードにハードコード
  password = "password123"

  # ネットワーク設定
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.rds.id]

  # [FAULT-RDS-02] パブリックアクセス有効
  publicly_accessible = true

  # [FAULT-RDS-01] Multi-AZ無効
  multi_az = false

  # [FAULT-RDS-03] ストレージ暗号化無効
  storage_encrypted = false

  # [FAULT-RDS-04] 自動バックアップ無効 (retention = 0)
  backup_retention_period = 0

  # [FAULT-RDS-06] 削除保護なし & 最終スナップショットスキップ
  deletion_protection       = false
  skip_final_snapshot       = true
  final_snapshot_identifier = null

  # パフォーマンスインサイト無効
  performance_insights_enabled = false

  # メンテナンスウィンドウ未設定（デフォルト値を使用）

  # パラメータグループ未設定（デフォルト値を使用）

  tags = {
    Name = "${var.project_name}-db"
  }
}
