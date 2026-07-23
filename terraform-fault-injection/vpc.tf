################################################################################
# VPC & ネットワーク構成
# 
# 注入された障害:
# [FAULT-NET-01] NATゲートウェイなし - プライベートサブネットからインターネットアクセス不可
# [FAULT-NET-02] 単一AZのみにサブネット配置 - 可用性の欠如
# [FAULT-NET-03] パブリックサブネットのルートテーブル未関連付け
################################################################################

# VPC
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${var.project_name}-vpc"
  }
}

# インターネットゲートウェイ
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-igw"
  }
}

################################################################################
# パブリックサブネット
# [FAULT-NET-02] 単一AZのみ - ALBは最低2AZ必要だが1つしかない
################################################################################
resource "aws_subnet" "public_a" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = "${var.aws_region}a"
  map_public_ip_on_launch = true

  tags = {
    Name = "${var.project_name}-public-a"
  }
}

# [FAULT-NET-02] 2つ目のパブリックサブネットが存在しない
# 本来は以下が必要:
# resource "aws_subnet" "public_c" {
#   vpc_id            = aws_vpc.main.id
#   cidr_block        = "10.0.2.0/24"
#   availability_zone = "${var.aws_region}c"
# }

################################################################################
# プライベートサブネット
# [FAULT-NET-01] NATゲートウェイが存在しないため、ECSタスクがECRからイメージをPullできない
################################################################################
resource "aws_subnet" "private_a" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.10.0/24"
  availability_zone = "${var.aws_region}a"

  tags = {
    Name = "${var.project_name}-private-a"
  }
}

resource "aws_subnet" "private_c" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.11.0/24"
  availability_zone = "${var.aws_region}c"

  tags = {
    Name = "${var.project_name}-private-c"
  }
}

################################################################################
# ルートテーブル
################################################################################

# パブリック用ルートテーブル
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "${var.project_name}-public-rt"
  }
}

# [FAULT-NET-03] パブリックサブネットへのルートテーブル関連付けが欠落
# 本来は以下が必要:
# resource "aws_route_table_association" "public_a" {
#   subnet_id      = aws_subnet.public_a.id
#   route_table_id = aws_route_table.public.id
# }
# → パブリックサブネットがデフォルトルートテーブル(IGWなし)を使用してしまう

# プライベート用ルートテーブル
# [FAULT-NET-01] NATゲートウェイへのルートがない
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id

  # NATゲートウェイへのルートが存在しない
  # route {
  #   cidr_block     = "0.0.0.0/0"
  #   nat_gateway_id = aws_nat_gateway.main.id
  # }

  tags = {
    Name = "${var.project_name}-private-rt"
  }
}

resource "aws_route_table_association" "private_a" {
  subnet_id      = aws_subnet.private_a.id
  route_table_id = aws_route_table.private.id
}

resource "aws_route_table_association" "private_c" {
  subnet_id      = aws_subnet.private_c.id
  route_table_id = aws_route_table.private.id
}
