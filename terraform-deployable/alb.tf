################################################################################
# Application Load Balancer
#
# デプロイは成功するが、以下の障害がデプロイ後に発現する:
# [FAULT-ALB-01] (修正済み) 2サブネット指定でデプロイは成功
# [FAULT-ALB-02] ヘルスチェックパスが /api/healthcheck → nginx は /api/healthcheck に
#                応答しないため、ターゲットが常に unhealthy
# [FAULT-ALB-03] ターゲットグループのポートが 8080 → コンテナはポート 80
#                → ヘルスチェック/リクエスト転送が到達しない
# [FAULT-ALB-04] アクセスログ無効 → 障害時のトラブルシュート困難
# [FAULT-ALB-05] HTTPのみでHTTPSなし → 通信が暗号化されない
################################################################################

# ALB本体（2サブネット指定 - デプロイ要件クリア）
resource "aws_lb" "main" {
  name               = "${var.project_name}-${var.environment}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]

  # 2AZのサブネットを指定（ALBのデプロイ要件を満たす）
  subnets = [
    aws_subnet.public_a.id,
    aws_subnet.public_c.id,
  ]

  enable_deletion_protection = false

  # [FAULT-ALB-04] アクセスログ設定なし

  tags = {
    Name = "${var.project_name}-${var.environment}-alb"
  }
}

# ターゲットグループ
# [FAULT-ALB-03] ポート8080を指定 → コンテナはポート80でリッスン → 不通
resource "aws_lb_target_group" "app" {
  name        = "${var.project_name}-${var.environment}-tg"
  port        = 8080
  protocol    = "HTTP"
  vpc_id      = aws_vpc.main.id
  target_type = "ip"

  # [FAULT-ALB-02] 存在しないヘルスチェックパス
  health_check {
    enabled             = true
    path                = "/api/healthcheck"
    port                = "traffic-port"
    protocol            = "HTTP"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    timeout             = 5
    interval            = 30
    matcher             = "200"
  }

  tags = {
    Name = "${var.project_name}-${var.environment}-tg"
  }
}

# HTTPリスナー
# [FAULT-ALB-05] HTTPのみ - HTTPSリダイレクトなし
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}
