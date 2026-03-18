################################################################################
# AWS Web Application Stack - Root Module
# Deploys: VPC, EC2 (Node.js), RDS MySQL, Security Groups
################################################################################

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Optional: Remote state backend (uncomment to use S3)
  # backend "s3" {
  #   bucket         = "your-terraform-state-bucket"
  #   key            = "webapp/terraform.tfstate"
  #   region         = "us-east-1"
  #   dynamodb_table = "terraform-state-lock"
  #   encrypt        = true
  # }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "Terraform"
    }
  }
}

################################################################################
# Data Sources
################################################################################

data "aws_availability_zones" "available" {
  state = "available"
}

################################################################################
# VPC Module
################################################################################

module "vpc" {
  source = "./modules/vpc"

  project_name       = var.project_name
  environment        = var.environment
  vpc_cidr           = var.vpc_cidr
  public_subnet_cidr = var.public_subnet_cidr
  private_subnet_cidrs = var.private_subnet_cidrs
  availability_zones = slice(data.aws_availability_zones.available.names, 0, 2)
}

################################################################################
# Security Groups Module
################################################################################

module "security_groups" {
  source = "./modules/security-groups"

  project_name   = var.project_name
  environment    = var.environment
  vpc_id         = module.vpc.vpc_id
  vpc_cidr       = var.vpc_cidr
  allowed_ssh_cidr = var.allowed_ssh_cidr
  app_port       = var.app_port
}

################################################################################
# EC2 Module (Node.js Web Server)
################################################################################

module "ec2" {
  source = "./modules/ec2"

  project_name      = var.project_name
  environment       = var.environment
  instance_type     = var.ec2_instance_type
  subnet_id         = module.vpc.public_subnet_id
  security_group_ids = [module.security_groups.ec2_sg_id]
  key_name          = var.key_pair_name
  app_port          = var.app_port

  # Pass DB connection info to EC2 user data
  db_host     = module.rds.db_host # RDS endpoint for EC2 to connect
  db_name     = var.db_name
  db_username = var.db_username
  db_password = var.db_password

  depends_on = [module.vpc, module.security_groups]
}

################################################################################
# RDS Module (MySQL Database)
################################################################################

module "rds" {
  source = "./modules/rds"

  project_name        = var.project_name
  environment         = var.environment
  subnet_ids          = module.vpc.private_subnet_ids
  security_group_ids  = [module.security_groups.rds_sg_id]
  db_instance_class   = var.db_instance_class
  db_name             = var.db_name
  db_username         = var.db_username
  db_password         = var.db_password
  db_allocated_storage = var.db_allocated_storage
  multi_az            = var.db_multi_az

  depends_on = [module.vpc, module.security_groups]
}
