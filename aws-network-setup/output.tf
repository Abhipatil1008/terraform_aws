output "vpc_id" {
  value = aws_vpc.main.id
}
/*output "ec2_instance_id" {
  value = aws_instance.app_server.id
}*/

/*output "ec2_public_ip" {
  value = aws_instance.app_server.public_ip
}*/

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

output "rds_secret_name" {
  value = aws_secretsmanager_secret.db_password_secret.name
}