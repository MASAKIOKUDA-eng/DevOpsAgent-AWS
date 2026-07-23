################################################################################
# Application Load Balancer
#
# 注入された障害:
# [FAULT-ALB-01] 単一サブネットのみ指定 - ALBは最低2AZ必要
# [FAULT-ALB-02] ヘルスチェックのパスが存在しないエンドポイント
# [FAULT-ALB-03] ターゲットグループのポートとコンテナポートの不一致
# [FAULT-ALB-04] アクセスログが無効化されている
################################################################################

# ALB本体
# [FAULT-ALB-01] subnetsに単一サブネットのみ → ALB作成が失敗する
resource "aws_lb" "main" {
  name               = "${var.project_name}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]

  # 単一サブネットのみ - ALBは最低2つの異なるAZのサブネットが必要
  subnets = [aws_subnet.public_a.id]

  # [FAULT-ALB-04] アクセスログ無効 - 監査・トラブルシュート不能
  enable_deletion_protection = false

  tags = {
    Name = "${var.project_name}-alb"
  }
}

# ターゲットグループ
# [FAULT-ALB-03] ポート8080を指定しているが、コンテナはポート3000で起動
resource "aws_lb_target_group" "app" {
  name        = "${var.project_name}-tg"
  port        = 8080
  protocol    = "HTTP"
  vpc_id      = aws_vpc.main.id
  target_type = "ip"

  # [FAULT-ALB-02] 存在しないヘルスチェックパス
  health_check {
    enabled             = true
    path                = "/api/healthcheck"  # アプリは /health で応答する
    port                = "traffic-port"
    protocol            = "HTTP"
    healthy_threshold   = 2
    unhealthy_threshold = 2
    timeout             = 3
    interval            = 5
    matcher             = "200"
  }

  tags = {
    Name = "${var.project_name}-tg"
  }
}

# HTTPリスナー
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  # HTTPS へのリダイレクトなし - 本来はHTTPSを使用すべき
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}
