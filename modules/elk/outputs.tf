output "service_id" {
  description = "K2 ID of the ELK service."
  value       = aws_paas_service.this.id
}

output "name" {
  description = "Name of the ELK service."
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

output "elasticsearch_endpoints" {
  description = "Unique Elasticsearch client addresses reported by K2."
  value       = local.client_addresses.elasticsearch
}

output "logstash_endpoints" {
  description = "Unique Logstash client addresses reported by K2."
  value       = local.client_addresses.logstash
}

output "logstash_beats_addresses" {
  description = "Logstash addresses for Beats, using the VM private IP on port 5044 for standalone when K2 publishes no Logstash address."
  value       = local.beats_addresses
}

output "kibana_endpoints" {
  description = "Unique Kibana client addresses reported by K2."
  value       = local.client_addresses.kibana
}
