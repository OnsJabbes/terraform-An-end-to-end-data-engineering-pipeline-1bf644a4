
# ─────────────────────────────────────────────────────────────────────────────
# Remote backend — state stored in S3, locking via DynamoDB
# (Provisioned by the bootstrap/ folder)
# ─────────────────────────────────────────────────────────────────────────────
terraform {
  backend "s3" {
    bucket         = "tfstate-an-end-to-end-data-engineering-pipeline-fqa0k8hs"
    key            = "infra/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "tflock-an-end-to-end-data-engineering-pipeline-fqa0k8hs"
    encrypt        = true
  }
}

terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

data "aws_region" "current" {}

data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

data "aws_subnet" "default" {
  for_each = toset(data.aws_subnets.default.ids)
  id       = each.value
}

locals {
  random_suffix       = random_string.suffix.result
  default_subnet_ids  = [for s in sort([for k, v in data.aws_subnet.default : v.id]) : s]
  selected_subnet_ids = length(local.default_subnet_ids) >= 2 ? slice(local.default_subnet_ids, 0, 2) : local.default_subnet_ids
  rds_username        = var.rds_username
  rds_password        = var.rds_password
  glue_script_key     = "scripts/${var.glue_job_base_name}.py"
}

resource "random_string" "suffix" {
  length  = 18
  upper   = false
  special = false
}

resource "aws_s3_bucket" "scripts" {
  bucket = "data-pipeline-scripts-${local.random_suffix}"
}

resource "aws_s3_bucket_versioning" "scripts" {
  bucket = aws_s3_bucket.scripts.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "scripts" {
  bucket                  = aws_s3_bucket.scripts.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket" "output" {
  bucket = "data-pipeline-output-${local.random_suffix}"
}

resource "aws_s3_bucket_versioning" "output" {
  bucket = aws_s3_bucket.output.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "output" {
  bucket                  = aws_s3_bucket.output.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_object" "glue_test_script" {
  bucket       = aws_s3_bucket.scripts.id
  key          = local.glue_script_key
  content_type = "text/x-python"
  content      = <<-EOF
import sys
from datetime import datetime

def main():
    print("TEST Glue script running at", datetime.utcnow().isoformat())
    print("Source bucket:", "${aws_s3_bucket.scripts.bucket}")
    print("Output bucket:", "${aws_s3_bucket.output.bucket}")

if __name__ == "__main__":
    main()
EOF
}

resource "aws_iam_role" "glue" {
  name = "data-pipeline-glue-role-${local.random_suffix}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "glue.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "glue_service" {
  role       = aws_iam_role.glue.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSGlueServiceRole"
}

resource "aws_iam_role_policy_attachment" "glue_admin" {
  role       = aws_iam_role.glue.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

resource "aws_iam_policy" "glue_s3_rds_access" {
  name = "data-pipeline-glue-access-${local.random_suffix}"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "S3Access"
        Effect = "Allow"
        Action = [
          "s3:*"
        ]
        Resource = [
          aws_s3_bucket.scripts.arn,
          "${aws_s3_bucket.scripts.arn}/*",
          aws_s3_bucket.output.arn,
          "${aws_s3_bucket.output.arn}/*"
        ]
      },
      {
        Sid    = "RDSAccess"
        Effect = "Allow"
        Action = [
          "rds:*",
          "ec2:Describe*",
          "ec2:CreateNetworkInterface",
          "ec2:DeleteNetworkInterface",
          "ec2:DescribeNetworkInterfaces",
          "ec2:AttachNetworkInterface",
          "ec2:DetachNetworkInterface"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "glue_custom_access" {
  role       = aws_iam_role.glue.name
  policy_arn = aws_iam_policy.glue_s3_rds_access.arn
}

resource "aws_security_group" "rds" {
  name        = "data-pipeline-rds-sg-${local.random_suffix}"
  description = "Open PostgreSQL access for Glue testing"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_db_subnet_group" "rds" {
  name       = "data-pipeline-rds-subnets-${local.random_suffix}"
  subnet_ids = local.selected_subnet_ids
}

resource "aws_db_instance" "rds" {
  identifier                          = "data-pipeline-rds-${local.random_suffix}"
  allocated_storage                   = 20
  max_allocated_storage               = 50
  storage_type                        = "gp3"
  engine                              = "postgres"
  engine_version                      = "16.3"
  instance_class                      = "db.t3.micro"
  db_name                             = var.rds_db_name
  username                            = local.rds_username
  password                            = local.rds_password
  port                                = 5432
  publicly_accessible                 = true
  db_subnet_group_name                = aws_db_subnet_group.rds.name
  vpc_security_group_ids              = [aws_security_group.rds.id]
  storage_encrypted                   = true
  multi_az                            = false
  backup_retention_period             = 7
  auto_minor_version_upgrade          = true
  apply_immediately                   = true
  skip_final_snapshot                 = true
  deletion_protection                 = false
  iam_database_authentication_enabled = false
}

resource "aws_glue_connection" "rds" {
  name            = "data-pipeline-rds-connection-${local.random_suffix}"
  connection_type = "NETWORK"
  description     = "Glue connection for PostgreSQL target in default VPC"

  physical_connection_requirements {
    subnet_id              = local.selected_subnet_ids[0]
    security_group_id_list = [aws_security_group.rds.id]
    availability_zone      = data.aws_subnet.default[local.selected_subnet_ids[0]].availability_zone
  }
}

resource "aws_glue_job" "etl" {
  name         = "data-pipeline-glue-${local.random_suffix}"
  role_arn     = aws_iam_role.glue.arn
  glue_version = "3.0"
  max_capacity = 0.0625
  max_retries  = 0
  timeout      = 60

  command {
    name            = "pythonshell"
    python_version  = "3.9"
    script_location = "s3://${aws_s3_bucket.scripts.bucket}/${aws_s3_object.glue_test_script.key}"
  }

  default_arguments = {
    "--job-language"                     = "python"
    "--enable-continuous-cloudwatch-log" = "true"
    "--TempDir"                          = "s3://${aws_s3_bucket.output.bucket}/temp/"
    "--SOURCE_BUCKET"                    = aws_s3_bucket.scripts.bucket
    "--OUTPUT_BUCKET"                    = aws_s3_bucket.output.bucket
    "--RDS_HOST"                         = aws_db_instance.rds.address
    "--RDS_PORT"                         = tostring(aws_db_instance.rds.port)
    "--RDS_DB_NAME"                      = aws_db_instance.rds.db_name
    "--RDS_USERNAME"                     = local.rds_username
    "--RDS_PASSWORD"                     = local.rds_password
  }

  connections = [aws_glue_connection.rds.name]

  lifecycle {
    ignore_changes = [tags_all]
  }

  depends_on = [
    aws_s3_object.glue_test_script,
    aws_iam_role_policy_attachment.glue_service,
    aws_iam_role_policy_attachment.glue_admin,
    aws_iam_role_policy_attachment.glue_custom_access,
    aws_db_instance.rds
  ]
}
