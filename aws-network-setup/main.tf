terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 4.0"
    }
  }
}

provider "aws" {
  region  = var.aws_region
  profile = var.aws_profile
}

# Creating VPC, gateways, subnets and route tables
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags = {
    Name = "${var.vpc_name}"
  }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id
  tags = {
    Name = "${var.vpc_name}-igw"
  }
}

resource "aws_subnet" "public" {
  count                   = length(var.availability_zones)
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.public_subnet_cidrs[count.index]
  availability_zone       = var.availability_zones[count.index]
  map_public_ip_on_launch = true
  tags = {
    Name = "${var.vpc_name}-public-${count.index + 1}"
  }
}

resource "aws_subnet" "private" {
  count             = length(var.availability_zones)
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.private_subnet_cidrs[count.index]
  availability_zone = var.availability_zones[count.index]
  tags = {
    Name = "${var.vpc_name}-private-${count.index + 1}"
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  tags = {
    Name = "${var.vpc_name}-public-rt"
  }
}

resource "aws_route" "public_internet_access" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.igw.id
}

resource "aws_route_table_association" "public" {
  count          = length(aws_subnet.public)
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id
  tags = {
    Name = "${var.vpc_name}-private-rt"
  }
}

resource "aws_route_table_association" "private" {
  count          = length(aws_subnet.private)
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}

# Security Group for Application
resource "aws_security_group" "application_sg" {
  vpc_id = aws_vpc.main.id
  name   = "${var.vpc_name}-application-sg"

  # Allow SSH
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Allow HTTP
  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Allow HTTPS
  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Allow Custom Application Port
  ingress {
    from_port   = var.app_port
    to_port     = var.app_port
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Allow all outbound traffic
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.vpc_name}-application-sg"
  }
}

# IAM Role for EC2
resource "aws_iam_role" "ec2_role" {
  name = var.iam_role_name

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })
}

# IAM Policy for S3 Access (Restricting to Required Actions)
resource "aws_iam_policy" "s3_access_policy" {
  name        = var.iam_policy_name
  description = "Policy to allow EC2 access to S3 bucket"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:GetObject",
          "s3:DeleteObject",
          "s3:ListBucket"
        ]
        Resource = [
          aws_s3_bucket.app_bucket.arn,
          "${aws_s3_bucket.app_bucket.arn}/*"
        ]
      }
    ]
  })
}

# Attach Policy to IAM Role
resource "aws_iam_role_policy_attachment" "ec2_s3_policy_attach" {
  role       = aws_iam_role.ec2_role.name
  policy_arn = aws_iam_policy.s3_access_policy.arn
}

# Create Instance Profile for EC2
resource "aws_iam_instance_profile" "ec2_instance_profile" {
  name = var.iam_instance_profile_name
  role = aws_iam_role.ec2_role.name
}


# EC2 Instance
resource "aws_instance" "app_server" {
  ami                     = var.custom_ami
  instance_type           = "t2.micro"
  subnet_id               = aws_subnet.public[0].id
  vpc_security_group_ids  = [aws_security_group.application_sg.id]
  key_name                = var.key_pair_name
  disable_api_termination = false
  iam_instance_profile    = aws_iam_instance_profile.ec2_instance_profile.name # Assign IAM role

  root_block_device {
    volume_size           = 25
    volume_type           = "gp2"
    delete_on_termination = true
  }

  #<TODO>User data comes here,which is needed for the webapp to connect to the RDS instance
  user_data = <<-EOF
              #!/bin/bash
              echo "DB_HOST=${aws_db_instance.rds_instance.address}" >> /etc/environment
              echo "DB_PORT=${var.rds_engine == "mysql" || var.rds_engine == "mariadb" ? 3306 : 5432}" >> /etc/environment
              echo "DB_NAME=${var.rds_db_name}" >> /etc/environment
              echo "DB_USER=${var.rds_master_username}" >> /etc/environment
              echo "DB_PASSWORD=${var.rds_master_password}" >> /etc/environment
              echo "S3_BUCKET=${aws_s3_bucket.app_bucket.id}" >> /etc/environment
              echo "AWS_REGION=${var.aws_region}" >> /etc/environment
              
              # Export variables so they are available in the session
              export DB_HOST=${aws_db_instance.rds_instance.address}
              export DB_PORT=${var.rds_engine == "mysql" || var.rds_engine == "mariadb" ? 3306 : 5432}
              export DB_NAME=${var.rds_db_name}
              export DB_USER=${var.rds_master_username}
              export DB_PASSWORD=${var.rds_master_password}
              export S3_BUCKET=${aws_s3_bucket.app_bucket.id}
              export AWS_REGION=${var.aws_region}

              # Reload environment variables
              source /etc/environment
              EOF
  tags = {
    Name = "${var.vpc_name}-app-server"
  }
}

# Generate a S3 bucket unique S3 bucket name using UUID
resource "random_uuid" "s3_bucket_uuid" {}

resource "aws_s3_bucket" "app_bucket" {
  bucket = "${var.s3_bucket_name_prefix}-${random_uuid.s3_bucket_uuid.result}"

  force_destroy = true # Allows Terraform to delete the bucket even if it has objects

  tags = {
    Name = "${var.s3_bucket_name_prefix}-s3-bucket"
  }
}

resource "aws_s3_bucket_versioning" "app_bucket_versioning" {
  bucket = aws_s3_bucket.app_bucket.id
  versioning_configuration {
    status = var.s3_enable_versioning ? "Enabled" : "Suspended"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "app_bucket_encryption" {
  bucket = aws_s3_bucket.app_bucket.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "app_bucket_lifecycle" {
  count  = var.s3_enable_lifecycle ? 1 : 0 # Use lifecycle policy only if enabled
  bucket = aws_s3_bucket.app_bucket.id

  rule {
    id     = "transition-to-IA"
    status = "Enabled"

    transition {
      days          = 30
      storage_class = "STANDARD_IA"
    }
  }
}

# Security Group for RDS
resource "aws_security_group" "rds_sg" {
  vpc_id = aws_vpc.main.id
  name   = "${var.vpc_name}-rds-sg"

  ingress {
    from_port       = var.rds_engine == "mysql" || var.rds_engine == "mariadb" ? 3306 : 5432
    to_port         = var.rds_engine == "mysql" || var.rds_engine == "mariadb" ? 3306 : 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.application_sg.id] # Allow only app SG
  }

  # Allow all outbound traffic (RDS can respond to queries)
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.vpc_name}-rds-sg"
  }
}

# RDS Parameter Group
resource "aws_db_parameter_group" "custom_pg" {
  name   = "custom-db-pg"
  family = "${var.rds_engine}${var.rds_engine_version}" # Choose based on MySQL, MariaDB, or PostgreSQL

  parameter {
    name  = "slow_query_log"
    value = "1"
  }

  parameter {
    name  = "long_query_time"
    value = "2"
  }

  parameter {
    name  = "general_log"
    value = "1"
  }

  tags = {
    Name = "custom-db-pg"
  }
}

# RDS Instance
resource "aws_db_instance" "rds_instance" {
  identifier              = var.rds_db_name
  engine                  = var.rds_engine
  engine_version          = var.rds_engine_version
  instance_class          = var.rds_instance_class
  allocated_storage       = var.rds_allocated_storage
  storage_type            = "gp2"
  multi_az                = var.rds_multi_az
  publicly_accessible     = false
  username                = var.rds_master_username
  password                = var.rds_master_password
  db_subnet_group_name    = aws_db_subnet_group.db_subnet_group.name
  vpc_security_group_ids  = [aws_security_group.rds_sg.id]
  parameter_group_name    = aws_db_parameter_group.custom_pg.name
  backup_retention_period = var.rds_backup_retention
  storage_encrypted       = var.rds_storage_encrypted
  skip_final_snapshot     = true

  tags = {
    Name = "${var.vpc_name}-rds-instance"
  }
}

# RDS Subnet Group (for private subnets)
resource "aws_db_subnet_group" "db_subnet_group" {
  name       = "db-subnet-group"
  subnet_ids = aws_subnet.private[*].id

  tags = {
    Name = "db-subnet-group"
  }
}



variable "aws_region" {}
variable "aws_profile" {}
variable "vpc_cidr" {}
variable "vpc_name" {}
variable "availability_zones" {}
variable "public_subnet_cidrs" {}
variable "private_subnet_cidrs" {}
variable "custom_ami" {}
variable "app_port" {}
variable "key_pair_name" {}

# RDS Configuration
variable "rds_engine" {}
variable "rds_engine_version" {}
variable "rds_instance_class" {}
variable "rds_db_name" {}
variable "rds_master_username" {}
variable "rds_master_password" {
  description = "Master password for RDS"
  type        = string
  sensitive   = true
}
variable "rds_allocated_storage" {}
variable "rds_backup_retention" {}
variable "rds_multi_az" {}
variable "rds_storage_encrypted" {}

# S3 Configuration
variable "s3_bucket_name_prefix" {}
variable "s3_enable_versioning" {}
variable "s3_enable_lifecycle" {}

# IAM Configuration for EC2 (S3 Access)
variable "iam_role_name" {}
variable "iam_policy_name" {}
variable "iam_instance_profile_name" {}

# Security Group Rules
variable "allow_ssh_cidr" {}
variable "allow_http_cidr" {}
variable "allow_app_cidr" {}

output "vpc_id" {
  value = aws_vpc.main.id
}
output "ec2_instance_id" {
  value = aws_instance.app_server.id
}

output "ec2_public_ip" {
  value = aws_instance.app_server.public_ip
}

output "application_security_group_id" {
  value = aws_security_group.application_sg.id
}

output "ec2_iam_role_name" {
  value = aws_iam_role.ec2_role.name
}

output "s3_bucket_name" {
  value = aws_s3_bucket.app_bucket.id
}

output "rds_endpoint" {
  value = aws_db_instance.rds_instance.address
}