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
  password                = aws_secretsmanager_secret_version.db_password_secret_version.secret_string #Using auto generated password
  db_subnet_group_name    = aws_db_subnet_group.db_subnet_group.name
  vpc_security_group_ids  = [aws_security_group.rds_sg.id]
  parameter_group_name    = aws_db_parameter_group.custom_pg.name
  backup_retention_period = var.rds_backup_retention
  storage_encrypted       = var.rds_storage_encrypted
  skip_final_snapshot     = true
  db_name                 = var.rds_db_name
  kms_key_id              = aws_kms_key.rds_kms.arn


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

# 1. Create the secret for db password
resource "aws_secretsmanager_secret" "db_password_secret" {
  name        = "rds-db-password-${random_id.secret_suffix.hex}"
  description = "Auto-generated RDS DB password stored securely"
  kms_key_id  = aws_kms_key.secrets_kms.arn
}

# 2.generate one
resource "random_password" "rds_password" {
  length           = 16
  special          = true
  override_special = "!#$%^&*()-_=+[]{}<>?"
}

resource "aws_secretsmanager_secret_version" "db_password_secret_version" {
  secret_id     = aws_secretsmanager_secret.db_password_secret.id
  secret_string = random_password.rds_password.result
}

resource "random_id" "secret_suffix" {
  byte_length = 4
}
