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

              # Write CloudWatch Agent configuration to a temporary file
              cat <<EOT > /home/csye6225/cloudwatch-config.json
              {
                "agent": {
                  "metrics_collection_interval": 10,
                  "logfile": "/var/logs/amazon-cloudwatch-agent.log"
                },
                "logs": {
                  "logs_collected": {
                    "files": {
                      "collect_list": [
                        {
                          "file_path": "/home/csye6225/healthcheckapi.log",
                          "log_group_name": "csye6225",
                          "log_stream_name": "webapp"
                        }
                      ]
                    }
                  },
                  "log_stream_name": "cloudwatch_log_stream"
                },
                "metrics":{
                  "metrics_collected":{
                    "statsd":{
                      "service_address":":8125",
                      "metrics_collection_interval":15,
                      "metrics_aggregation_interval":300
                    }
                  }
                }
              }
              EOT

              # Ensure proper permissions for CloudWatch access
              sudo chmod 644 /home/csye6225/cloudwatch-config.json
              sudo chmod 644 /home/csye6225/healthcheckapi.log || true  # In case the log isn't created yet
              sudo chmod o+x /home/csye6225
              
              # Fetch and start the CloudWatch agent with the configuration file
              sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
                  -a fetch-config \
                  -m ec2 \
                  -c file:/home/csye6225/cloudwatch-config.json \
                  -s

              EOF
  tags = {
    Name = "${var.vpc_name}-app-server"
  }
}