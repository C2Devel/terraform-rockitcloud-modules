output "service_id" {
  description = "K2 ID of the Kafka service."
  value       = aws_paas_service.this.id
}

output "name" {
  description = "Name of the Kafka service."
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
  value = tomap({
    for name, address_sets in {
      for endpoint in aws_paas_service.this.endpoints : endpoint.name => endpoint.addresses...
    } : name => setunion(toset([]), address_sets...)
  })
}

output "instances" {
  description = "Map of service instances keyed by VM ID, with each VM's ENI ID, role, private IP, and status."
  value = tomap({
    for instance in aws_paas_service.this.instances : instance.instance_id => {
      instance_id  = instance.instance_id
      interface_id = instance.interface_id
      role         = instance.role
      private_ip   = instance.private_ip
      status       = instance.status
    } if instance.instance_id != null && instance.instance_id != ""
  })
}

locals {
  # K2 publishes "node" or "node,coordinator" for the main profile.
  # Compare role sets so ordering and whitespace cannot hide a broker.
  main_node_roles = toset([
    for role in try(split(",", one(one(aws_paas_service.this.nodes).main).role), []) :
    lower(trimspace(role))
  ])
  main_is_broker = contains(local.main_node_roles, "node")

  broker_endpoints = flatten([
    for instance in aws_paas_service.this.instances : instance.endpoints
    if try(
      length(regexall("(?i)(^|[^a-z0-9])(broker|server)([^a-z0-9]|$)", instance.role)) > 0 ||
      (local.main_is_broker && local.main_node_roles == toset([
        for role in split(",", instance.role) : lower(trimspace(role))
      ])),
      false,
    )
  ])

  # Match bare host:port and Kafka listener URIs, preserving the host K2 advertised.
  client_address_pattern = "(?i)^(?:(?P<scheme>[a-z][a-z0-9+._-]*)://)?(?P<host>\\[[a-f0-9:.]+\\]|[a-z0-9_.-]+):(?P<port>[0-9]{1,5})$"
  client_name_pattern    = "(?i)^(apache kafka|kafka|broker|client)([-_ ](client|broker|listener|tls|ssl|plaintext))*$"
  client_schemes         = ["kafka", "kafka+ssl", "kafka+tls", "tcp", "tls", "ssl", "plaintext", "sasl_ssl", "sasl_plaintext"]

  # K2 documents 9092 as the client port. A named Kafka listener may publish a different port.
  broker_endpoint_addresses = flatten([
    for endpoint in local.broker_endpoints : [
      for address in try(regexall(local.client_address_pattern, endpoint.address), []) :
      "${address.host}:${address.port}"
      if(address.scheme == null ? true : contains(local.client_schemes, lower(address.scheme))) &&
      tonumber(address.port) > 0 && tonumber(address.port) <= 65535 &&
      (address.port == "9092" || can(regex(local.client_name_pattern, endpoint.name)))
    ]
  ])
}

output "bootstrap_servers" {
  description = "Sorted distinct host:port addresses from the Kafka client endpoints K2 publishes for broker instances."
  value       = sort(distinct(local.broker_endpoint_addresses))
}
