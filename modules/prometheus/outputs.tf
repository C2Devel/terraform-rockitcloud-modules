output "service_id" {
  description = "K2 ID of the Prometheus service."
  value       = aws_paas_service.this.id
}

output "name" {
  description = "Name of the Prometheus service."
  value       = aws_paas_service.this.name
}

output "status" {
  description = "Status of the service reported by K2."
  value       = aws_paas_service.this.status
}

output "vpc_id" {
  description = "ID of the VPC reported by K2 for the service."
  value       = aws_paas_service.this.vpc_id
}

output "auto_created_security_group_ids" {
  description = "IDs of security groups created by K2 for the service."
  value       = aws_paas_service.this.auto_created_security_group_ids
}

output "endpoints" {
  description = "Map from endpoint name to the set of addresses published by K2."
  value       = local.service_endpoints
}

output "prometheus_endpoints" {
  description = "Sorted unique Prometheus addresses published by the service and its VM."
  value       = local.client_endpoints.prometheus
}

output "alertmanager_endpoints" {
  description = "Sorted unique Alertmanager addresses published by the service and its VM."
  value       = local.client_endpoints.alertmanager
}

output "grafana_endpoints" {
  description = "Sorted unique Grafana addresses published by the service and its VM."
  value       = local.client_endpoints.grafana
}

output "instances" {
  description = "Map of service instances keyed by VM ID, with each VM's ENI ID, role, private IP, status, and endpoints."
  value = tomap({
    for instance in aws_paas_service.this.instances : instance.instance_id => {
      instance_id  = instance.instance_id
      interface_id = instance.interface_id
      role         = instance.role
      private_ip   = instance.private_ip
      status       = instance.status
      endpoints    = instance.endpoints
    } if instance.instance_id != null && instance.instance_id != ""
  })
}

output "environment_version" {
  description = "K2 PaaS environment version of the service."
  value       = aws_paas_service.this.environment_version
}

output "supported_features" {
  description = "Features available in the service environment."
  value       = aws_paas_service.this.supported_features
}

output "data_volume_size_gb" {
  description = "Data volume size in GiB reported by the provider."
  value       = aws_paas_service.this.data_volume[0].size
}

output "auto_disk_expansion_status" {
  description = "K2 automatic disk expansion status, or null when the policy is absent."
  value       = one(aws_paas_service.this.auto_disk_expansion[*].status)
}
