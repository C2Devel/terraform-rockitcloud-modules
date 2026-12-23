provider "aws" {
  region = var.region
}

module "mongodb" {
  source = "../.."

  name               = "orders-mongo"
  engine_version     = "7.0"
  topology           = "replica_set"
  node_count         = var.node_count
  instance_type      = var.instance_type
  ssh_key_name       = var.ssh_key_name
  subnet_ids         = var.subnet_ids
  security_group_ids = var.security_group_ids

  data_volume         = { type = "gp2", size = 64 }
  auto_disk_expansion = { condition_value = 80, max_size_gb = 128 }

  parameters = {
    profile                       = "slowOp"
    slowms                        = 200
    storage_engine_cache_size_gib = 1.5
  }

  backup_settings = {
    enabled         = true
    bucket_name     = var.backup_bucket
    user_login      = var.backup_user_login
    start_time      = "02:30"
    expiration_days = 14
  }

  users          = ["orders_app"]
  user_passwords = { orders_app = var.orders_app_password }
  databases = {
    orders = {
      backup_enabled = true
      grants         = { orders_app = ["readWrite"] }
    }
  }
}

output "service_id" {
  value = module.mongodb.service_id
}

output "endpoints" {
  description = "Named MongoDB endpoints reported by K2."
  value       = module.mongodb.endpoints
}

output "instances" {
  description = "MongoDB nodes and their reported roles."
  value       = module.mongodb.instances
}
