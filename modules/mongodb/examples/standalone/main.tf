provider "aws" {
  region = var.region
}

module "mongodb" {
  source = "../.."

  name               = "mongo-standalone"
  engine_version     = "7.0"
  topology           = "standalone"
  instance_type      = var.instance_type
  subnet_ids         = [var.subnet_id]
  security_group_ids = var.security_group_ids
  ssh_key_name       = var.ssh_key_name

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
