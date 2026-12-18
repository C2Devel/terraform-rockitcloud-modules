provider "aws" {
  region = var.region
}

module "kafka" {
  source = "../.."

  name                  = "kafka-dedicated"
  engine_version        = "3.7.0"
  topology              = "dedicated"
  broker_count          = var.broker_count
  instance_type         = var.instance_type
  subnet_ids            = var.subnet_ids
  network_interface_ids = var.network_interface_ids
  security_group_ids    = var.security_group_ids
  ssh_key_name          = var.ssh_key_name

  data_volume = { type = "gp2", size = 32 }

  coordinator = {
    instance_type = var.coordinator_instance_type
    data_volume   = { type = "gp2", size = 32 }
  }
}

output "service_id" {
  value = module.kafka.service_id
}

output "bootstrap_servers" {
  description = "Kafka client addresses for the broker instances."
  value       = module.kafka.bootstrap_servers
}

output "endpoints" {
  description = "Named service endpoints published by K2."
  value       = module.kafka.endpoints
}

output "instances" {
  description = "Instances with their roles and network interfaces."
  value       = module.kafka.instances
}
