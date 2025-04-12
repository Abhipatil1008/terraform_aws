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
      #sse_algorithm = "AES256" #use this if you want to utilize default S3-managed keys (SSE-S3)
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.s3_kms.arn #using your own KMS key to encrypt everything in S3 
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