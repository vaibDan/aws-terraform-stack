################################################################################
# RDS Module
# Creates: RDS MySQL instance in private subnets with subnet group
################################################################################

################################################################################
# DB Subnet Group (requires min 2 AZs)
################################################################################

resource "aws_db_subnet_group" "main" {
  name        = "${var.project_name}-${var.environment}-db-subnet-group"
  description = "Subnet group for ${var.project_name} RDS MySQL"
  subnet_ids  = var.subnet_ids

  tags = {
    Name = "${var.project_name}-${var.environment}-db-subnet-group"
  }
}

################################################################################
# DB Parameter Group (MySQL 8.0 tuning)
################################################################################

resource "aws_db_parameter_group" "main" {
  name        = "${var.project_name}-${var.environment}-mysql8-params"
  family      = "mysql8.0"
  description = "Custom parameter group for ${var.project_name} MySQL 8.0"

  parameter {
    name  = "character_set_server"
    value = "utf8mb4"
  }

  parameter {
    name  = "collation_server"
    value = "utf8mb4_unicode_ci"
  }

  parameter {
    name  = "max_connections"
    value = "100"
  }

  parameter {
    name  = "slow_query_log"
    value = "1"
  }

  parameter {
    name  = "long_query_time"
    value = "2"
  }

  tags = {
    Name = "${var.project_name}-${var.environment}-mysql8-params"
  }

  lifecycle {
    create_before_destroy = true
  }
}

################################################################################
# RDS MySQL Instance
################################################################################

resource "aws_db_instance" "main" {
  identifier = "${var.project_name}-${var.environment}-mysql"

  # Engine
  engine               = "mysql"
  engine_version       = "8.0"
  instance_class       = var.db_instance_class
  parameter_group_name = aws_db_parameter_group.main.name

  # Storage
  allocated_storage     = var.db_allocated_storage
  max_allocated_storage = var.db_allocated_storage * 2  # Auto-scaling up to 2x
  storage_type          = "gp3"
  storage_encrypted     = true

  # Database credentials
  db_name  = var.db_name
  username = var.db_username
  password = var.db_password

  # Network
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = var.security_group_ids
  publicly_accessible    = false  # Private subnet only

  # Availability
  multi_az               = var.multi_az
  availability_zone      = var.multi_az ? null : null  # AWS picks AZ for single

  # Backup and maintenance
  backup_retention_period   = var.environment == "prod" ? 7 : 1
  backup_window             = "03:00-04:00"
  maintenance_window        = "Mon:04:00-Mon:05:00"
  delete_automated_backups  = var.environment != "prod"

  # Monitoring
  monitoring_interval = 0  # Set to 60 for enhanced monitoring (requires IAM role)
  enabled_cloudwatch_logs_exports = ["error", "slowquery"]

  # Protection
  deletion_protection       = var.environment == "prod" ? true : false #Cannot delete prod RDS without disabling protection first
  skip_final_snapshot       = var.environment != "prod"
  final_snapshot_identifier = var.environment == "prod" ? "${var.project_name}-${var.environment}-final-snapshot" : null

  # Apply changes immediately in non-prod
  apply_immediately = var.environment != "prod" #in dev means parameter group changes and instance modifications take effect immediately — no waiting for the maintenance window. In prod, changes wait for the maintenance window to avoid unexpected restarts during business hours.


  tags = {
    Name = "${var.project_name}-${var.environment}-mysql"
    Role = "Database"
  }

  depends_on = [aws_db_subnet_group.main]
}
