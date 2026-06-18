variable "aws_region" {
  type        = string
  description = "AWS region"
  default     = "us-east-1"
}

variable "glue_job_base_name" {
  type        = string
  description = "Base name for the Glue job"
  default     = "data-pipeline-glue"
}

variable "rds_db_name" {
  type        = string
  description = "PostgreSQL database name"
  default     = "pipeline"
}

variable "rds_username" {
  type        = string
  description = "PostgreSQL master username"
  default     = "pipelineadmin"
}

variable "rds_password" {
  type        = string
  description = "PostgreSQL master password"
  sensitive   = true
}
