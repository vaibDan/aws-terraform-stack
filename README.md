# AWS Web Application Stack — Terraform (Modular)

Deploy a production-ready web application infrastructure on AWS using Terraform with a clean modular architecture.

## Architecture Diagram

![Architecture](docs/architecture.png)

## Module Structure

```
aws-terraform/
├── main.tf                    # Root: wires all modules together
├── variables.tf               # Root: all input variables
├── outputs.tf                 # Root: key deployment outputs
├── terraform.tfvars.example   # Example values (copy → terraform.tfvars)
├── scripts/
│   └── user_data.sh           # EC2 bootstrap: Node.js + PM2 + Nginx
└── modules/
    ├── vpc/                   # VPC, Subnets, IGW,  Route Tables
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    ├── security-groups/       # EC2 SG + RDS SG (least-privilege)
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    ├── ec2/                   # Ubuntu 22.04 + Node.js 20 + PM2 + Nginx
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    └── rds/                   # MySQL 8.0, private subnets, encrypted
        ├── main.tf
        ├── variables.tf
        └── outputs.tf
```

## Prerequisites

| Tool | Version |
|------|---------|
| Terraform | >= 1.5.0 |
| AWS CLI | >= 2.x |
| AWS Account | With IAM permissions for EC2, RDS, VPC |

### Required IAM Permissions
Your AWS credentials need permissions for:
- `ec2:*` — VPC, subnets, IGW, EC2 instances, security groups
- `rds:*` — RDS instances, subnet groups, parameter groups
- `elasticloadbalancing:*` *(optional, for future ALB)*

---

## Quick Start

### 1. Configure AWS credentials
```bash
aws configure
# or
export AWS_ACCESS_KEY_ID="your-key"
export AWS_SECRET_ACCESS_KEY="your-secret"
export AWS_DEFAULT_REGION="us-east-1"
```

### 2. Clone & configure
```bash
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your values
```

### 3. Create an EC2 key pair (for SSH access)
```bash
aws ec2 create-key-pair \
  --key-name my-ec2-keypair \
  --query 'KeyMaterial' \
  --output text > my-ec2-keypair.pem
chmod 400 my-ec2-keypair.pem
```

### 4. Deploy
```bash
terraform init
terraform validate  
terraform plan
terraform apply
```

### 5. Access your app
After `apply` completes, Terraform outputs:
```
app_url      = "http://<EC2_PUBLIC_IP>:3000"
ssh_command  = "ssh -i my-ec2-keypair.pem ubuntu@<EC2_PUBLIC_IP>"
rds_endpoint = "<rds-host>:3306"
```

---

## Configuration Reference

| Variable | Default | Description |
|----------|---------|-------------|
| `aws_region` | `us-east-1` | AWS region |
| `project_name` | `webapp` | Prefix for all resources |
| `environment` | `dev` | `dev` / `staging` / `prod` |
| `vpc_cidr` | `10.0.0.0/16` | VPC CIDR block |
| `ec2_instance_type` | `t3.micro` | EC2 size |
| `key_pair_name` | `""` | Existing key pair for SSH |
| `allowed_ssh_cidr` | `0.0.0.0/0` | ⚠️ Restrict in production |
| `app_port` | `3000` | Node.js port |
| `db_instance_class` | `db.t3.micro` | RDS size |
| `db_name` | `appdb` | Database name |
| `db_username` | `admin` | DB master user |
| `db_password` | *(required)* | DB master password (sensitive) |
| `db_multi_az` | `false` | Enable Multi-AZ for RDS |

---

## Node.js Application Endpoints

Once deployed, the app exposes:

| Endpoint | Method | Description |
|----------|--------|-------------|
| `/` | GET | Homepage with infra info |
| `/health` | GET | Health check (JSON) |
| `/db-check` | GET | MySQL connectivity test |
| `/init-db` | GET | Create `items` table |
| `/items` | GET | List all items |
| `/items` | POST | Create item `{"name":"x"}` |

---

## Security Highlights

- **RDS is not publicly accessible** — only reachable from EC2 via security group
- **Storage encrypted** — both EC2 EBS and RDS use encryption at rest
- **IMDSv2 enforced** — EC2 instance metadata protected against SSRF
- **Private subnets** — RDS never gets a public IP
- **Least-privilege SGs** — RDS SG only allows port 3306 from EC2 SG ID (not CIDR)
- **Sensitive variables** — DB password marked `sensitive = true`

---

## Teardown

```bash
terraform destroy
```

> ⚠️ In `prod` environment, `deletion_protection = true` on RDS and EC2 termination protection are enabled. Disable them first if you need to destroy prod resources.

---

## Production Checklist

- [ ] Restrict `allowed_ssh_cidr` to your IP
- [ ] Set `environment = "prod"` to enable deletion protection + 7-day backups
- [ ] Set `db_multi_az = true` for high availability
- [ ] Use AWS Secrets Manager instead of tfvars for `db_password`
- [ ] Enable S3 remote state backend (uncomment in `main.tf`)
- [ ] Add an Application Load Balancer in front of EC2
- [ ] Set up CloudWatch alarms for CPU, RDS connections, disk
