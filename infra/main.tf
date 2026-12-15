terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = { source = "hashicorp/aws", version = ">= 6.23.0, < 7.0" }
  }
}
provider "aws" {
  region              = var.region
  allowed_account_ids = [var.account_id]
  default_tags {
    tags = { Project = "SmartCart", Lab = var.bucket_prefix }
  }
}
variable "account_id" { default = "868859238853" }
variable "region" { default = "ap-south-1" }
variable "client_cidr" { type = string }
variable "instance_type" { default = "t3.medium" }
variable "bucket_prefix" { type = string }
variable "windows_exporter_version" { type = string }
variable "github_repo" { default = "geethasamynathan/smartcart-demo-L3" }
variable "create_github_oidc" {
  type    = bool
  default = true
}
resource "aws_vpc" "lab" {
  cidr_block           = "10.42.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "smartcart-vpc" }
}
resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.lab.id
  cidr_block              = "10.42.1.0/24"
  map_public_ip_on_launch = true
  tags                    = { Name = "smartcart-public" }
}
resource "aws_internet_gateway" "lab" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "smartcart-igw" }
}
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.lab.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.lab.id
  }
  tags = { Name = "smartcart-public-rt" }
}
resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}
resource "aws_iam_role" "ec2" {
  name_prefix        = "smartcart-ec2-"
  assume_role_policy = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = { Service = "ec2.amazonaws.com" }, Action = "sts:AssumeRole" }] })
}
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}
resource "aws_iam_role_policy" "ec2_s3" {
  role = aws_iam_role.ec2.name
  policy = jsonencode({ Version = "2012-10-17", Statement = [
    { Effect = "Allow", Action = ["s3:ListBucket", "s3:GetBucketLocation"], Resource = [for b in aws_s3_bucket.artifacts : b.arn] },
    { Effect = "Allow", Action = ["s3:GetObject", "s3:GetObjectVersion"], Resource = [for b in aws_s3_bucket.artifacts : "${b.arn}/*"] },
    { Effect = "Allow", Action = ["s3:PutObject"], Resource = ["${aws_s3_bucket.artifacts["recovery"].arn}/*", "${aws_s3_bucket.artifacts["evidence"].arn}/*"] }
  ] })
}
resource "aws_iam_instance_profile" "ec2" {
  name_prefix = "smartcart-ec2-"
  role        = aws_iam_role.ec2.name
}
resource "aws_iam_openid_connect_provider" "github" {
  count          = var.create_github_oidc ? 1 : 0
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}
resource "aws_iam_role" "github" {
  count       = var.create_github_oidc ? 1 : 0
  name_prefix = "smartcart-github-"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect = "Allow"

        Principal = {
          Federated = aws_iam_openid_connect_provider.github[0].arn
        }

        Action = "sts:AssumeRoleWithWebIdentity"

        Condition = {
          StringEquals = {
            "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
            "token.actions.githubusercontent.com:sub" = "repo:geethasamynathan@25630669/smartcart-demo-L3@1497316363:ref:refs/heads/main"
          }
        }
      }
    ]
  })
}
resource "aws_iam_role_policy" "github" {
  count = var.create_github_oidc ? 1 : 0
  role  = aws_iam_role.github[0].name
  policy = jsonencode({ Version = "2012-10-17", Statement = [
    { Effect = "Allow", Action = ["s3:ListBucket", "s3:GetBucketLocation"], Resource = [for b in aws_s3_bucket.artifacts : b.arn] },
    { Effect = "Allow", Action = ["s3:GetObject", "s3:PutObject", "s3:GetObjectVersion"], Resource = [for b in aws_s3_bucket.artifacts : "${b.arn}/*"] },
    { Effect = "Allow", Action = "ssm:SendCommand", Resource = [aws_instance.web.arn, "arn:aws:ssm:${var.region}::document/AWS-RunPowerShellScript"] },
    { Effect = "Allow", Action = ["ssm:GetCommandInvocation", "ssm:ListCommandInvocations", "ssm:DescribeInstanceInformation", "ec2:DescribeInstances"], Resource = "*" }
  ] })
}
data "aws_ssm_parameter" "windows" { name = "/aws/service/ami-windows-latest/Windows_Server-2022-English-Full-Base" }
resource "aws_security_group" "web" {
  name_prefix = "smartcart-"
  vpc_id      = aws_vpc.lab.id
  dynamic "ingress" {
    for_each = toset([80, 9182])
    content {
      from_port   = ingress.value
      to_port     = ingress.value
      protocol    = "tcp"
      cidr_blocks = [var.client_cidr]
    }
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}
resource "aws_s3_bucket" "artifacts" {
  for_each = toset(["releases", "recovery", "evidence"])
  bucket   = "${var.bucket_prefix}-${each.key}"
}
resource "aws_s3_bucket_public_access_block" "artifacts" {
  for_each                = aws_s3_bucket.artifacts
  bucket                  = each.value.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
resource "aws_s3_bucket_versioning" "artifacts" {
  for_each = aws_s3_bucket.artifacts
  bucket   = each.value.id
  versioning_configuration { status = "Enabled" }
}
resource "aws_s3_bucket_server_side_encryption_configuration" "artifacts" {
  for_each = aws_s3_bucket.artifacts
  bucket   = each.value.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}
resource "aws_instance" "web" {
  depends_on = [aws_route_table_association.public, aws_iam_role_policy_attachment.ssm, aws_iam_role_policy.ec2_s3]
  credit_specification { cpu_credits = "standard" }
  ami                         = nonsensitive(data.aws_ssm_parameter.windows.value)
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.public.id
  associate_public_ip_address = true
  vpc_security_group_ids      = [aws_security_group.web.id]
  iam_instance_profile        = aws_iam_instance_profile.ec2.name
  root_block_device {
    volume_type           = "gp3"
    volume_size           = 50
    encrypted             = true
    delete_on_termination = true
  }
  metadata_options { http_tokens = "required" }
  user_data = templatefile("${path.module}/bootstrap.ps1", { client_cidr = var.client_cidr, exporter_version = var.windows_exporter_version })
  tags      = { Name = "smartcart-windows", Project = "SmartCart" }
}
output "instance_id" { value = aws_instance.web.id }
output "public_ip" { value = aws_instance.web.public_ip }
output "buckets" { value = { for k, v in aws_s3_bucket.artifacts : k => v.bucket } }
output "github_role_arn" { value = try(aws_iam_role.github[0].arn, "") }
output "github_repo" { value = var.github_repo }

output "vpc_id" { value = aws_vpc.lab.id }
output "subnet_id" { value = aws_subnet.public.id }
output "instance_profile_name" { value = aws_iam_instance_profile.ec2.name }
output "website_url" { value = "http://${aws_instance.web.public_ip}" }
output "metrics_url" { value = "http://${aws_instance.web.public_ip}:9182/metrics" }
