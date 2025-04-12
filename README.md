# AWS Infrastructure Setup and Deployment using Terraform

## Overview

This project provisions a complete AWS infrastructure for a scalable Spring Boot web application using **Terraform**. It supports deployment in both **dev** and **demo** environments, enabling automated CI/CD workflows with GitHub Actions and Packer.

---

## Key Features

- **Modular VPC setup** with public and private subnets
- **Application Load Balancer** with HTTPS support (SSL via ACM and Namecheap)
- **Auto Scaling Group** with Launch Template and rolling updates
- **RDS** with Secrets Manager integration and encryption
- **S3 bucket** with encryption, lifecycle rules, and private access
- **IAM roles and policies** for EC2 instance permissions
- **KMS keys** for encrypting EC2 volumes, RDS, S3, and Secrets Manager
- **CI/CD integration** with GitHub Actions to build AMI and trigger instance refresh in the demo environment

---

## Prerequisites

- [Terraform](https://www.terraform.io/downloads)
- [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/install-cliv2.html)
- Two AWS CLI profiles configured:
  - `dev` for development account
  - `demo` for demo account
- GitHub Secrets set for:
  - AWS access keys (dev and demo)
  - GCP service account key (if applicable)
  - CI/CD variables like DB credentials and profile name

---

## Deployment Instructions

1. **Initialize Terraform**

```bash
terraform init
```

2. **Configure Variables**

Update the appropriate `.tfvars` file (`variables.tfvars`) for the environment you're deploying:

```hcl
aws_profile     = "dev"
aws_region      = "us-east-1"
environment     = "dev"
domain_name     = "abhishekpatil.me"
ssl_cert_arn    = "<ACM_CERTIFICATE_ARN>"
hosted_zone_id  = "<ROUTE53_HOSTED_ZONE_ID>"
```

3. **Apply Infrastructure**

```bash
terraform apply -var-file="variables.tfvars"
```

4. **Destroy Infrastructure (if needed)**

```bash
terraform destroy -var-file="variables.tfvars"
```

---

## CI/CD Workflow

GitHub Actions is configured to automate the following:

- Build and package the Spring Boot application (`.jar`)
- Use **Packer** to create a custom AMI for AWS and share it with the demo account
- Create a new version of the EC2 **Launch Template** using the latest AMI
- Trigger a rolling **Instance Refresh** on the Auto Scaling Group in the demo environment
- Wait until all instances are healthy and running the new AMI

This ensures that every new PR merge triggers an automated production-grade deployment.

---

## SSL Certificate Setup

### For Dev Environment (ACM)

- An ACM certificate is created in AWS
- DNS validation is completed using Route 53
- The certificate ARN is passed via `ssl_cert_arn` in the `.tfvars` file

### For Demo Environment (Namecheap)

The SSL certificate is obtained from Namecheap and manually imported into ACM using the following command:

```bash
aws acm import-certificate   --certificate fileb://demo_abhishekpatil_me.crt   --private-key fileb://demo_abhishekpatil_me.key   --certificate-chain fileb://demo_abhishekpatil_me.ca-bundle   --region us-east-1
```

This certificate is then used in the Load Balancer HTTPS listener for the demo environment.

---

## Security and Encryption

- **KMS Keys**:
  - `ec2_kms` — for encrypting EC2 EBS volumes
  - `rds_kms` — for encrypting RDS
  - `s3_kms` — for encrypting the S3 bucket
  - `secrets_kms` — for encrypting credentials in Secrets Manager

- **Secrets Manager**:
  - Stores the RDS database password securely
  - Password is fetched in EC2 user data at launch time via AWS CLI

- **IAM Roles**:
  - EC2 role has scoped access to only the required services (S3, CloudWatch, Secrets Manager, KMS)

---

## Demo Instructions

To demonstrate a working CI/CD pipeline:

1. Create a new `/cicd` endpoint in your application (copy of `/healthz`)
2. Push the change to a new branch and raise a Pull Request
3. Upon merge:
   - A new AMI is built via GitHub Actions
   - Shared to the demo account
   - A new Launch Template version is created with the AMI
   - Auto Scaling Group performs a rolling update
4. Once completed, access the new endpoint:

```bash
curl https://demo.abhishekpatil.me/cicd
```

Expected result: `200 OK`

---

## Conclusion

This infrastructure is designed for high availability, secure communication, and zero-downtime deployments using modern DevOps tools. It adheres to best practices for scalable cloud-native applications with automated CI/CD pipelines.
