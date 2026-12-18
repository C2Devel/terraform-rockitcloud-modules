provider "aws" {
  region = var.region
}

module "mongodb" {
  source = "../.."

  name               = "mongo-arbitrator"
  engine_version     = "7.0"
  topology           = "arbitrator"
  instance_type      = var.instance_type
  security_group_ids = var.security_group_ids
  ssh_key_name       = var.ssh_key_name

  network_interface_ids        = var.network_interface_ids
  delete_interfaces_on_destroy = false

  data_volume = { type = "gp2", size = 64 }

  users          = ["orders_app"]
  user_passwords = { orders_app = var.orders_app_password }
  databases = {
    orders = {
      grants = { orders_app = ["readWrite"] }
    }
  }
}

output "service_id" {
  value = module.mongodb.service_id
}

output "endpoints" {
  value = module.mongodb.endpoints
}

output "instances" {
  description = "MongoDB nodes and their reported roles."
  value       = module.mongodb.instances
}
