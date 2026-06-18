output "random_suffix" {
  value = random_string.suffix.result
}

output "aws_region" {
  value = data.aws_region.current.name
}

output "scripts_bucket_name" {
  value = aws_s3_bucket.scripts.bucket
}

output "scripts_bucket_arn" {
  value = aws_s3_bucket.scripts.arn
}

output "scripts_bucket_regional_domain_name" {
  value = aws_s3_bucket.scripts.bucket_regional_domain_name
}

output "output_bucket_name" {
  value = aws_s3_bucket.output.bucket
}

output "output_bucket_arn" {
  value = aws_s3_bucket.output.arn
}

output "output_bucket_regional_domain_name" {
  value = aws_s3_bucket.output.bucket_regional_domain_name
}

output "glue_test_script_s3_uri" {
  value = "s3://${aws_s3_bucket.scripts.bucket}/${aws_s3_object.glue_test_script.key}"
}

output "glue_job_name" {
  value = aws_glue_job.etl.id
}

output "glue_job_arn" {
  value = aws_glue_job.etl.arn
}

output "glue_connection_name" {
  value = aws_glue_connection.rds.name
}

output "glue_connection_id" {
  value = aws_glue_connection.rds.id
}

output "rds_identifier" {
  value = aws_db_instance.rds.id
}

output "rds_arn" {
  value = aws_db_instance.rds.arn
}

output "rds_address" {
  value = aws_db_instance.rds.address
}

output "rds_endpoint" {
  value = aws_db_instance.rds.endpoint
}

output "rds_port" {
  value = aws_db_instance.rds.port
}

output "rds_db_name" {
  value = aws_db_instance.rds.db_name
}

output "rds_username" {
  value = aws_db_instance.rds.username
}

output "rds_password" {
  value     = var.rds_password
  sensitive = true
}

output "rds_security_group_id" {
  value = aws_security_group.rds.id
}

output "rds_subnet_group_name" {
  value = aws_db_subnet_group.rds.name
}
