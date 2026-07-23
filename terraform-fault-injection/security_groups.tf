################################################################################
# セキュリティグループ
#
# 注入された障害:
# [FAULT-SEC-01] ALBのSGが全ポート開放 (0.0.0.0/0 全許可)
# [FAULT-SEC-02] ECSのSGがALBからのトラフィックを許可していない（ポート不一致）
# [FAULT-SEC-03] RDSのSGが0.0.0.0/0からのアクセスを許可（パブリック公開）
# [FAULT-SEC-04] ECSからRDSへの通信がSGで許可されていない
################################################################################

# ALB用セキュリティグループ
# [FAULT-SEC-01] 全ポートを0.0.0.0/0に開放 - 本来はHTTP/HTTPSのみにすべき
resource "aws_security_group" "alb" {
  name        = "${var.project_name}-alb-sg"
  description = "Security group for ALB"
  vpc_id      = aws_vpc.main.id

  # 全トラフィック許可 - 本来はport 80, 443のみ
  ingress {
    description = "Allow all inbound"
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
    Name = "${var.project_name}-alb-sg"
  }
}

# ECS用セキュリティグループ
# [FAULT-SEC-02] ALBからのポート8080を許可しているが、コンテナはポート3000で起動
resource "aws_security_group" "ecs" {
  name        = "${var.project_name}-ecs-sg"
  description = "Security group for ECS tasks"
  vpc_id      = aws_vpc.main.id

  # ポート不一致: ALBはポート3000にフォワードするが、SGはポート8080のみ許可
  ingress {
    description     = "Allow from ALB"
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
    Name = "${var.project_name}-ecs-sg"
  }
}

# RDS用セキュリティグループ
# [FAULT-SEC-03] 0.0.0.0/0からのアクセスを許可 - RDSがパブリックに公開
# [FAULT-SEC-04] ECSのSGからのアクセスではなくCIDRで制限 - しかも範囲が間違い
resource "aws_security_group" "rds" {
  name        = "${var.project_name}-rds-sg"
  description = "Security group for RDS"
  vpc_id      = aws_vpc.main.id

  # [FAULT-SEC-03] 全世界からDBポートへのアクセスを許可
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
    Name = "${var.project_name}-rds-sg"
  }
}
