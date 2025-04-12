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
    cidr_blocks = ["0.0.0.0/0"] #replace this with your laptop's ip address to allow SSH only from your personal laptop
  }

  # Allow HTTP
  /*ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }*/

  # Allow HTTPS
  /*ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }*/

  # Allow Custom Application Port
  ingress {
    from_port       = var.app_port
    to_port         = var.app_port
    protocol        = "tcp"
    security_groups = [aws_security_group.load_balancer_sg.id]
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

# Launch Template
resource "aws_launch_template" "web_app_lt" {
  name          = "csye6225-webapp-launch-template"
  image_id      = var.custom_ami
  instance_type = "t3.micro"
  key_name      = var.key_pair_name

  network_interfaces {
    associate_public_ip_address = true
    security_groups             = [aws_security_group.application_sg.id]
  }

  iam_instance_profile {
    name = aws_iam_instance_profile.ec2_instance_profile.name
  }

  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size           = 8
      volume_type           = "gp3"
      encrypted             = true
      kms_key_id            = aws_kms_key.ec2_kms.arn #adding encryption keys for Ec2 instances 
      delete_on_termination = true
    }
  }

  user_data = base64encode(<<-EOF
              #!/bin/bash
              apt update -y && apt install unzip curl -y
              curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
              unzip awscliv2.zip
              sudo ./aws/install
              echo "DB_HOST=${aws_db_instance.rds_instance.address}" >> /etc/environment
              echo "DB_PORT=${var.rds_engine == "mysql" || var.rds_engine == "mariadb" ? 3306 : 5432}" >> /etc/environment
              echo "DB_NAME=${var.rds_db_name}" >> /etc/environment
              echo "DB_USER=${var.rds_master_username}" >> /etc/environment

              # echo "DB_PASSWORD=${var.rds_master_password}" >> /etc/environment
              # Fetch DB password from Secrets Manager
              SECRET_VALUE=$(aws secretsmanager get-secret-value --secret-id ${aws_secretsmanager_secret.db_password_secret.name} --region ${var.aws_region} --query SecretString --output text)
              echo "DB_PASSWORD=$SECRET_VALUE" >> /etc/environment

              echo "S3_BUCKET=${aws_s3_bucket.app_bucket.id}" >> /etc/environment
              echo "AWS_REGION=${var.aws_region}" >> /etc/environment
              
              # Export variables so they are available in the session
              export DB_HOST=${aws_db_instance.rds_instance.address}
              export DB_PORT=${var.rds_engine == "mysql" || var.rds_engine == "mariadb" ? 3306 : 5432}
              export DB_NAME=${var.rds_db_name}
              export DB_USER=${var.rds_master_username}

              #export DB_PASSWORD=${var.rds_master_password}
              export DB_PASSWORD=$SECRET_VALUE
              
              export S3_BUCKET=${aws_s3_bucket.app_bucket.id}
              export AWS_REGION=${var.aws_region}
              

              # Reload environment variables
              source /etc/environment

              # Write CloudWatch Agent configuration to a file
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
  )
}

# Autoscaling group
resource "aws_autoscaling_group" "web_app_asg" {
  name                = "csye6225-asg"
  min_size            = 3
  max_size            = 5
  desired_capacity    = 3
  vpc_zone_identifier = aws_subnet.public[*].id
  health_check_type   = "EC2"

  launch_template {
    id      = aws_launch_template.web_app_lt.id
    version = "$Latest"
  }

  target_group_arns = [aws_lb_target_group.web_app_tg.arn]

  tag {
    key                 = "Name"
    value               = "web-app-instance"
    propagate_at_launch = true
  }
}

# Scale-up and Scale-down policies:
resource "aws_autoscaling_policy" "scale_up" {
  name                   = "scale-up"
  scaling_adjustment     = 1
  adjustment_type        = "ChangeInCapacity"
  cooldown               = 60
  autoscaling_group_name = aws_autoscaling_group.web_app_asg.name
}

resource "aws_autoscaling_policy" "scale_down" {
  name                   = "scale-down"
  scaling_adjustment     = -1
  adjustment_type        = "ChangeInCapacity"
  cooldown               = 60
  autoscaling_group_name = aws_autoscaling_group.web_app_asg.name
}

# trigger for scale-up
resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  alarm_name          = "cpu-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 60
  statistic           = "Average"
  threshold           = var.scale_up_threshold
  alarm_description   = "Scale up when CPU > threshold%"
  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.web_app_asg.name
  }

  alarm_actions = [aws_autoscaling_policy.scale_up.arn]
}

# trigger for scale-down
resource "aws_cloudwatch_metric_alarm" "cpu_low" {
  alarm_name          = "cpu-low"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 60
  statistic           = "Average"
  threshold           = var.scale_down_threshold
  alarm_description   = "Scale down when CPU < threshold%"
  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.web_app_asg.name
  }

  alarm_actions = [aws_autoscaling_policy.scale_down.arn]
}

