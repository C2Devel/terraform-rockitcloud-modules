provider "aws" {
  region = var.region
}

module "elasticsearch" {
  source = "../.."

  name               = "es-cluster"
  engine_version     = "8.17"
  topology           = "cluster"
  node_count         = var.node_count
  instance_type      = var.instance_type
  subnet_ids         = var.subnet_ids
  security_group_ids = var.security_group_ids
  ssh_key_name       = var.ssh_key_name
  password           = var.elasticsearch_password

  data_volume = { type = "gp2", size = 64 }

  kibana = {}
}

output "service_id" {
  value = module.elasticsearch.service_id
}

output "endpoints" {
  description = "Named Elasticsearch and Kibana endpoints published by K2."
  value       = module.elasticsearch.endpoints
}

output "instances" {
  description = "Instances and their roles, network interfaces, and addresses reported by K2."
  value       = module.elasticsearch.instances
}
