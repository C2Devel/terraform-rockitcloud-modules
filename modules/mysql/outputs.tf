output "service_id" {
  description = "Service id reported by K2 Cloud."
  value       = aws_paas_service.this.id
}

output "service_name" {
  description = "Service name reported by K2 Cloud."
  value       = aws_paas_service.this.name
}

output "status" {
  description = "Status reported by K2 Cloud."
  value       = aws_paas_service.this.status
}

output "service_type" {
  description = "Service type reported by K2 Cloud."
  value       = aws_paas_service.this.service_type
}

output "vpc_id" {
  description = "Vpc id reported by K2 Cloud."
  value       = aws_paas_service.this.vpc_id
}

output "endpoints" {
  description = "Endpoints reported by K2 Cloud."
  value       = aws_paas_service.this.endpoints
}

output "instances" {
  description = "Instances reported by K2 Cloud."
  value       = aws_paas_service.this.instances
}

output "auto_created_security_group_ids" {
  description = "Auto created security group ids reported by K2 Cloud."
  value       = aws_paas_service.this.auto_created_security_group_ids
}

output "environment_version" {
  description = "Environment version reported by K2 Cloud."
  value       = aws_paas_service.this.environment_version
}

output "supported_features" {
  description = "Supported features reported by K2 Cloud."
  value       = aws_paas_service.this.supported_features
}

output "error_code" {
  description = "Error code reported by K2 Cloud."
  value       = aws_paas_service.this.error_code
}

output "error_description" {
  description = "Error description reported by K2 Cloud."
  value       = aws_paas_service.this.error_description
}
