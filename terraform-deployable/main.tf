################################################################################
# AWS シンプル Web サービス - デプロイ可能版
# ALB + ECS Fargate + RDS PostgreSQL
################################################################################

terraform {
  required_version = ">= 1.5.0, <= 1.17.3"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "= 5.100.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "= 3.9.1"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}
