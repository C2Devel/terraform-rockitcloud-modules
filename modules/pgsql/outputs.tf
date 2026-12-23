output "service_id" {
  description = "K2 ID of the PostgreSQL service."
  value       = aws_paas_pgsql.this.id
}

output "name" {
  description = "Name of the PostgreSQL service."
  value       = aws_paas_pgsql.this.name
}

output "status" {
  description = "Status of the service reported by K2."
  value       = aws_paas_pgsql.this.status
}

output "environment_version" {
  description = "PaaS environment version reported by K2."
  value       = aws_paas_pgsql.this.environment_version
}

output "vpc_id" {
  description = "ID of the service VPC."
  value       = aws_paas_pgsql.this.vpc_id
}

output "auto_created_security_group_ids" {
  description = "IDs of security groups created by K2 for the service."
  value       = aws_paas_pgsql.this.auto_created_security_group_ids
}

output "endpoints" {
  description = "Service endpoint names and addresses published by K2."
  value       = aws_paas_pgsql.this.endpoints
}

output "instances" {
  description = "Service instances with roles and addresses as reported by K2."
  value       = aws_paas_pgsql.this.instances
}

output "user_ids" {
  description = "Map of managed user names to their K2 user IDs."
  value       = tomap({ for name, user in aws_paas_pgsql_user.this : name => user.user_id })

  # Also catch unused passwords when there are no user resource instances.
  precondition {
    condition     = length(setsubtract(local.password_names, local.user_names)) == 0
    error_message = "Each key in user_passwords must name a managed user."
  }
}

output "database_ids" {
  description = "Map of managed database names to their K2 database IDs."
  value       = tomap({ for name, database in aws_paas_pgsql_database.this : name => database.database_id })
}
