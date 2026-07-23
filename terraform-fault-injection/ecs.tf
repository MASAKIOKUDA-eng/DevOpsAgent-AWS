################################################################################
# ECS Fargate サービス
#
# 注入された障害:
# [FAULT-ECS-01] タスク定義のCPU/メモリが極端に不足
# [FAULT-ECS-02] desired_count=1 で冗長性なし
# [FAULT-ECS-03] コンテナポート(3000)とターゲットグループポート(8080)の不一致
# [FAULT-ECS-04] ログ設定が欠落 - CloudWatch Logsへの出力なし
# [FAULT-ECS-05] IAMロールにECRからのPull権限がない
################################################################################

# ECSクラスター
resource "aws_ecs_cluster" "main" {
  name = "${var.project_name}-cluster"

  # Container Insightsが無効 - 監視・メトリクス取得不能
  setting {
    name  = "containerInsights"
    value = "disabled"
  }

  tags = {
    Name = "${var.project_name}-cluster"
  }
}

# タスク実行ロール
# [FAULT-ECS-05] ECR Pull権限がないため、イメージ取得に失敗する
resource "aws_iam_role" "ecs_task_execution" {
  name = "${var.project_name}-ecs-task-execution"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name = "${var.project_name}-ecs-task-execution"
  }
}

# [FAULT-ECS-05] 本来は AmazonECSTaskExecutionRolePolicy をアタッチすべき
# resource "aws_iam_role_policy_attachment" "ecs_task_execution" {
#   role       = aws_iam_role.ecs_task_execution.name
#   policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
# }

# タスク定義
# [FAULT-ECS-01] CPU: 128, Memory: 256 は Node.js アプリには不十分
# [FAULT-ECS-03] コンテナポート3000だがTGは8080を期待
resource "aws_ecs_task_definition" "app" {
  family                   = "${var.project_name}-app"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "128"    # 極端に少ない - 最低256が必要
  memory                   = "256"    # 極端に少ない - 最低512が推奨
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn

  container_definitions = jsonencode([
    {
      name  = "app"
      image = "123456789012.dkr.ecr.ap-northeast-1.amazonaws.com/myapp:latest"

      # [FAULT-ECS-03] コンテナはポート3000だが、TGはポート8080にヘルスチェック
      portMappings = [
        {
          containerPort = 3000
          protocol      = "tcp"
        }
      ]

      # [FAULT-ECS-04] ログ設定なし - 障害時のデバッグ不能
      # logConfiguration = {
      #   logDriver = "awslogs"
      #   options = {
      #     "awslogs-group"         = "/ecs/${var.project_name}"
      #     "awslogs-region"        = var.aws_region
      #     "awslogs-stream-prefix" = "app"
      #   }
      # }

      environment = [
        {
          name  = "PORT"
          value = "3000"
        },
        {
          # DBの接続情報をハードコード - Secrets Managerを使うべき
          name  = "DATABASE_URL"
          value = "postgresql://admin:password123@${var.project_name}-db.cluster-xxxx.ap-northeast-1.rds.amazonaws.com:5432/myapp"
        }
      ]

      essential = true
    }
  ])

  tags = {
    Name = "${var.project_name}-task-def"
  }
}

# ECSサービス
# [FAULT-ECS-02] desired_count=1 で単一タスクのみ - 耐障害性なし
resource "aws_ecs_service" "app" {
  name            = "${var.project_name}-service"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.app.arn
  desired_count   = 1  # 冗長性なし
  launch_type     = "FARGATE"

  # デプロイ設定 - ローリングアップデートの設定が不適切
  deployment_minimum_healthy_percent = 0    # 全タスク停止を許可
  deployment_maximum_percent         = 100  # スケールアップ不可

  network_configuration {
    subnets          = [aws_subnet.private_a.id, aws_subnet.private_c.id]
    security_groups  = [aws_security_group.ecs.id]
    assign_public_ip = false  # NATもないためインターネットアクセス不可
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.app.arn
    container_name   = "app"
    container_port   = 3000
  }

  # Auto Scalingなし - トラフィック増加に対応不能

  tags = {
    Name = "${var.project_name}-service"
  }
}
