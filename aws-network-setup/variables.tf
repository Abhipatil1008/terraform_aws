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
variable "iam_s3_policy_name" {}
variable "iam_cloudwatch_policy_name" {}
variable "iam_instance_profile_name" {}

# Security Group Rules
variable "allow_ssh_cidr" {}
variable "allow_http_cidr" {}
variable "allow_app_cidr" {}

variable "environment" {
  description = "Environment name (e.g., dev or demo)"
  type        = string
}

variable "domain_name" {
  description = "Root domain name"
  type        = string
}

variable "hosted_zone_id" {
  description = "Hosted zone ID for the subdomain (e.g., dev.abhishekpatil.me)"
  type        = string
}

variable "scale_up_threshold" {
  description = "CPU utilization percentage to trigger scale-up"
  type        = number
  default     = 15 # temporary testing value, change it to 5 later if required
}

variable "scale_down_threshold" {
  description = "CPU utilization percentage to trigger scale-down"
  type        = number
  default     = 10 # temporary testing value, change it to 3 later if required
}

variable "ssl_cert_arn" {
  description = "SSL Certificate ARN for HTTPS listener"
  type        = string
}

