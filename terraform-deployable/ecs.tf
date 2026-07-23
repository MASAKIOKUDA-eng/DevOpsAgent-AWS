################################################################################
# ECS Fargate サービス
#
# デプロイは成功するが、以下の障害がデプロイ後に発現する:
# [FAULT-ECS-01] (修正済み) CPU/Memory を Fargate有効値 256/512 に修正
# [FAULT-ECS-02] desired_count=1 → 冗長性なし、デプロイ時にダウンタイム発生
# [FAULT-ECS-03] コンテナポート80だが、TGはポート8080・SGもポート8080
#                → ヘルスチェック失敗・トラフィック到達不能
# [FAULT-ECS-04] CloudWatch Logsのログ設定なし → 障害調査不能
# [FAULT-ECS-05] タスク実行ロールにポリシー未アタッチ → イメージpull失敗
# [FAULT-ECS-06] デプロイ設定 minimum_healthy=0, maximum=100 → ダウンタイム許容
################################################################################

# CloudWatch Log Group（存在はするがコンテナ定義で参照されない）
resource "aws_cloudwatch_log_group" "ecs" {
  name              = "/ecs/${var.project_name}-${var.environment}"
  retention_in_days = 7

  tags = {
    Name = "${var.project_name}-${var.environment}-logs"
  }
}

# ECSクラスター
resource "aws_ecs_cluster" "main" {
  name = "${var.project_name}-${var.environment}-cluster"

  # Container Insights無効 → 詳細メトリクスなし
  setting {
    name  = "containerInsights"
    value = "disabled"
  }

  tags = {
    Name = "${var.project_name}-${var.environment}-cluster"
  }
}

# タスク実行ロール
resource "aws_iam_role" "ecs_task_execution" {
  name = "${var.project_name}-${var.environment}-ecs-exec-role"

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
    Name = "${var.project_name}-${var.environment}-ecs-exec-role"
  }
}

# [FAULT-ECS-05] AmazonECSTaskExecutionRolePolicy をアタッチしていない
# → ECRからのイメージpull権限もCloudWatch Logs書き込み権限もない
# → タスク起動時に "CannotPullContainerError" が発生する
#
# 修正するなら以下を有効化:
# resource "aws_iam_role_policy_attachment" "ecs_task_execution" {
#   role       = aws_iam_role.ecs_task_execution.name
#   policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
# }

# タスク定義
resource "aws_ecs_task_definition" "app" {
  family                   = "${var.project_name}-${var.environment}-app"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = var.ecs_cpu
  memory                   = var.ecs_memory
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn

  container_definitions = jsonencode([
    {
      name  = "app"
      image = var.container_image  # nginx:latest (Docker Hub)

      # コンテナはポート80でリッスン
      # しかしTGはポート8080、SGもポート8080を許可 → 不整合
      portMappings = [
        {
          containerPort = var.container_port  # 80
          protocol      = "tcp"
        }
      ]

      # [FAULT-ECS-04] logConfiguration なし → ログ出力されない
      # Log Groupは作成したが、ここで参照していない
      # logConfiguration = {
      #   logDriver = "awslogs"
      #   options = {
      #     "awslogs-group"         = "/ecs/${var.project_name}-${var.environment}"
      #     "awslogs-region"        = var.aws_region
      #     "awslogs-stream-prefix" = "app"
      #   }
      # }

      environment = [
        {
          name  = "NGINX_PORT"
          value = tostring(var.container_port)
        }
      ]

      essential = true
    }
  ])

  tags = {
    Name = "${var.project_name}-${var.environment}-task-def"
  }
}

# ECSサービス
resource "aws_ecs_service" "app" {
  name            = "${var.project_name}-${var.environment}-service"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.app.arn
  launch_type     = "FARGATE"

  # [FAULT-ECS-02] 冗長性なし
  desired_count = 1

  # [FAULT-ECS-06] デプロイ時に全タスク停止を許可 → ダウンタイム発生
  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 100

  network_configuration {
    subnets = [
      aws_subnet.private_a.id,
      aws_subnet.private_c.id,
    ]
    security_groups  = [aws_security_group.ecs.id]
    assign_public_ip = false  # プライベートサブネット + NATなし → インターネット不通
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.app.arn
    container_name   = "app"
    container_port   = var.container_port  # 80
  }

  # Auto Scaling なし → トラフィック増加に対応不能

  depends_on = [aws_lb_listener.http]

  tags = {
    Name = "${var.project_name}-${var.environment}-service"
  }
}
