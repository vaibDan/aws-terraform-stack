################################################################################
# Root Module - Outputs
################################################################################

output "vpc_id" {
  description = "ID of the created VPC"
  value       = module.vpc.vpc_id
}

output "public_subnet_id" {
  description = "ID of the public subnet"
  value       = module.vpc.public_subnet_id
}

output "private_subnet_ids" {
  description = "IDs of the private subnets"
  value       = module.vpc.private_subnet_ids
}

output "ec2_public_ip" {
  description = "Public IP address of the EC2 web server"
  value       = module.ec2.public_ip
}

output "ec2_public_dns" {
  description = "Public DNS name of the EC2 web server"
  value       = module.ec2.public_dns
}

output "app_url" {
  description = "URL to access the Node.js application"
  value       = "http://${module.ec2.public_ip}:${var.app_port}"
}

output "rds_endpoint" {
  description = "Connection endpoint for the RDS MySQL instance"
  value       = module.rds.db_endpoint
  sensitive   = false
}

output "rds_port" {
  description = "Port for the RDS MySQL instance"
  value       = module.rds.db_port
}

output "ec2_sg_id" {
  description = "Security group ID for the EC2 instance"
  value       = module.security_groups.ec2_sg_id
}

output "rds_sg_id" {
  description = "Security group ID for the RDS instance"
  value       = module.security_groups.rds_sg_id
}

output "ssh_command" {
  description = "SSH command to connect to the EC2 instance"
  value       = var.key_pair_name != "" ? "ssh -i ${var.key_pair_name}.pem ubuntu@${module.ec2.public_ip}" : "No key pair configured"
}
