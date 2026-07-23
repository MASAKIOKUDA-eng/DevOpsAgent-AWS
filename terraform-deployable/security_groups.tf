################################################################################
# セキュリティグループ
#
# デプロイは成功するが、以下の障害がデプロイ後に発現する:
# [FAULT-SEC-01] ALB SGが全ポート・全プロトコルを0.0.0.0/0から許可（過剰許可）
# [FAULT-SEC-02] ECS SGがポート8080を許可 → コンテナはポート80でリッスン（不一致）
#                → ALBからECSへのトラフィックがドロップされる
# [FAULT-SEC-03] RDS SGが0.0.0.0/0からポート5432を許可（パブリック公開）
# [FAULT-SEC-04] RDS SGにECS SGからの明示的許可がない
#                → 0.0.0.0/0で結果的に通るが、ベストプラクティス違反
################################################################################

# ALB用セキュリティグループ
# [FAULT-SEC-01] 全ポート・全プロトコルを許可 - 攻撃対象領域が最大化
resource "aws_security_group" "alb" {
  name        = "${var.project_name}-${var.environment}-alb-sg"
  description = "Security group for ALB"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "Allow all inbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-${var.environment}-alb-sg"
  }
}

# ECS用セキュリティグループ
# [FAULT-SEC-02] ポート8080のみ許可 - コンテナはポート80で起動するため通信不通
resource "aws_security_group" "ecs" {
  name        = "${var.project_name}-${var.environment}-ecs-sg"
  description = "Security group for ECS tasks"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "Allow from ALB on port 8080"
    from_port       = 8080
    to_port         = 8080
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-${var.environment}-ecs-sg"
  }
}

# RDS用セキュリティグループ
# [FAULT-SEC-03] 0.0.0.0/0からのPostgreSQLアクセスを許可 - 重大なセキュリティリスク
# [FAULT-SEC-04] ECS SGからの明示的許可がない（0.0.0.0/0で事実上通るが非推奨）
resource "aws_security_group" "rds" {
  name        = "${var.project_name}-${var.environment}-rds-sg"
  description = "Security group for RDS"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "Allow PostgreSQL from anywhere"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-${var.environment}-rds-sg"
  }
}
