################################################################################
# AWS DevOps Agent 障害検知テスト - メイン設定
# 注意: このコードは意図的に障害を含んでいます
################################################################################

terraform {
  required_version = ">= 1.5.0, <= 1.17.3"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "= 5.100.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "devops-agent-fault-test"
      Environment = "test"
      ManagedBy   = "terraform"
    }
  }
}
