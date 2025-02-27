# AWS Infrastructure Setup with Terraform

## Learning Objectives

This assignment focuses on setting up AWS networking resources such as Virtual Private Cloud (VPC), Internet Gateway, Route Table, and Routes using Terraform. You will also configure an EC2 instance with the necessary security groups and EBS volume settings.

## Prerequisites

- **AWS CLI** must be installed and configured on your local machine:
  - Create a **dev** profile for your development AWS account.
  - Create a **demo** profile for your demo AWS account.
  - Ensure both profiles are set to the AWS region closest to you.

- **Terraform** must be installed for infrastructure setup and teardown.

## Steps

### 1. Install and Configure AWS CLI

Follow the [official AWS CLI installation guide](https://docs.aws.amazon.com/cli/latest/userguide/install-cliv2-linux.html) to install and configure the AWS CLI on your development machine.

- Create **dev** and **demo** profiles in your AWS CLI configuration.
- Ensure both profiles are set to use the region closest to you.

### 2. Set Up Networking Infrastructure with Terraform

Using Terraform, set up the following resources:

- **VPC (Virtual Private Cloud)**
- **Internet Gateway**
- **Route Table** and **Routes**

Ensure all resource names are unique, especially when setting up multiple networks within the same account.

### 3. Application Security Group

Create an **EC2 Security Group** that allows TCP traffic on the following ports:

- Port 22 (SSH)
- Port 80 (HTTP)
- Port 443 (HTTPS)
- The port your application runs on

This security group will be referred to as the **application security group** and will be attached to your EC2 instance.

### 4. EC2 Instance Setup

Create an EC2 instance within the VPC created by Terraform (do not use the default VPC). Ensure the following:

- The EC2 instance uses your **custom AMI**.
- The EC2 instance is launched within the **application security group**.
- The **EBS volumes** are terminated when the EC2 instance is terminated.

#### EC2 Instance Parameters:

| Parameter                    | Value                     |
|------------------------------|---------------------------|
| Amazon Machine Image (AMI)    | Your custom AMI           |
| Protect against accidental termination | No            |
| Root Volume Size              | 25 GB                     |
| Root Volume Type              | General Purpose SSD (GP2) |

### 5. Terraform Setup and Teardown

Use Terraform scripts to set up and tear down all resources (VPC, Internet Gateway, Route Table, EC2 Security Group, and EC2 instance). Ensure the infrastructure is properly managed and cleaned up after use.

---

## Conclusion

After completing this assignment, you will have set up basic networking resources and an EC2 instance with a custom AMI in AWS using Terraform. This assignment provides a foundational understanding of AWS infrastructure management and security group configurations.

