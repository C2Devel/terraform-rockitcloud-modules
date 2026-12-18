output "service_id" {
  description = "K2 ID of the MongoDB service."
  value       = aws_paas_service.this.id
}

output "name" {
  description = "Name of the MongoDB service."
  value       = aws_paas_service.this.name
}

output "status" {
  description = "Status of the MongoDB service reported by K2."
  value       = aws_paas_service.this.status
}

output "vpc_id" {
  description = "ID of the service VPC."
  value       = aws_paas_service.this.vpc_id
}

output "endpoints" {
  description = "Service endpoint names and address sets published by K2."
  value       = aws_paas_service.this.endpoints
}

output "instances" {
  description = "Service instances with roles, IDs, and addresses as reported by K2."
  value       = aws_paas_service.this.instances
}

output "auto_created_security_group_ids" {
  description = "IDs of security groups created by K2 for the service."
  value       = aws_paas_service.this.auto_created_security_group_ids
}
