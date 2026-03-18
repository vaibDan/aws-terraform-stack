################################################################################
# EC2 Module
# Creates: EC2 instance with Ubuntu + Node.js, using latest Ubuntu 22.04 AMI
################################################################################

################################################################################
# Data Source: Latest Ubuntu 22.04 LTS AMI
################################################################################

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical (Ubuntu publisher)

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

################################################################################
# User Data (Bootstrap Script)
# Terraform variables are injected as exports at the top.
# The rest of the script is loaded as a plain file() so Terraform never
# tries to template the embedded JavaScript (which also uses ${} syntax).
################################################################################

locals {
  user_data = <<-USERDATA
    #!/bin/bash
    # --- Injected by Terraform ---
    export TF_APP_PORT="${var.app_port}"
    export TF_DB_HOST="${var.db_host}"
    export TF_DB_NAME="${var.db_name}"
    export TF_DB_USER="${var.db_username}"
    export TF_DB_PASSWORD="${var.db_password}"
    # --- End Terraform injection ---
    ${file("${path.module}/../../scripts/user_data.sh")}
  USERDATA
}


# ################################################################################
# # User Data (Bootstrap Script)
# ################################################################################

# locals {
#   user_data = templatefile("${path.module}/../../scripts/user_data.sh", {
#     app_port    = var.app_port
#     db_host     = var.db_host
#     db_name     = var.db_name
#     db_username = var.db_username
#     db_password = var.db_password
#   })
# }

################################################################################
# EC2 Instance
################################################################################

resource "aws_instance" "web" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = var.security_group_ids
  key_name               = var.key_name != "" ? var.key_name : null

  user_data                   = local.user_data
  user_data_replace_on_change = false

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 20
    delete_on_termination = true
    encrypted             = true

    tags = {
      Name = "${var.project_name}-${var.environment}-ec2-root-volume"
    }
  }

  # Prevent accidental termination in production
  disable_api_termination = var.environment == "prod" ? true : false

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required" # IMDSv2 for security
    http_put_response_hop_limit = 1
  }

  tags = {
    Name = "${var.project_name}-${var.environment}-web-server"
    Role = "WebServer"
    OS   = "Ubuntu-22.04"
  }
}

# ################################################################################
# # Elastic IP for EC2 (stable public IP)
# ################################################################################

# resource "aws_eip" "web" {
#   instance   = aws_instance.web.id
#   domain     = "vpc"
#   depends_on = [aws_instance.web]

#   tags = {
#     Name = "${var.project_name}-${var.environment}-web-eip"
#   }
# }
