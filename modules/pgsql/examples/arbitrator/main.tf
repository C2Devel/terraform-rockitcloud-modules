provider "aws" {
  region = var.region
}

module "pgsql" {
  source = "../.."

  name           = "pgsql-arbitrator"
  engine_version = "16"
  topology       = "arbitrator"

  network_interface_ids = var.network_interface_ids
  replication_mode      = var.replication_mode

  instance_type      = var.instance_type
  security_group_ids = var.security_group_ids
  ssh_key_name       = var.ssh_key_name

  root_volume = { type = "gp2", size = 32 }
  data_volume = { type = "gp2", size = 64 }

  users = {
    orders_owner = {}
  }
  user_passwords = {
    orders_owner = var.database_password
  }
  databases = {
    orders = {
      owner = "orders_owner"
    }
  }
}

output "service_id" {
  value = module.pgsql.service_id
}

output "endpoints" {
  value = module.pgsql.endpoints
}
