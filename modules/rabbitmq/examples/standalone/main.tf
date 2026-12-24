provider "aws" {
  region = var.region
}

module "rabbitmq" {
  source = "../.."

  name               = "rmq-standalone"
  engine_version     = "4.2"
  node_count         = 1
  instance_type      = var.instance_type
  subnet_ids         = [var.subnet_id]
  security_group_ids = var.security_group_ids
  ssh_key_name       = var.ssh_key_name
  password           = var.rabbitmq_password

  data_volume = { type = "gp2", size = 64 }
}

output "service_id" {
  value = module.rabbitmq.service_id
}

output "endpoints" {
  description = "Named RabbitMQ endpoints published by K2."
  value       = module.rabbitmq.endpoints
}

output "instances" {
  description = "RabbitMQ nodes with their roles, network interfaces and private IP addresses."
  value       = module.rabbitmq.instances
}
