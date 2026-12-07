provider "aws" {
  region = var.region
}

module "redis" {
  source = "../.."

  name               = "redis-native-6"
  topology           = "native_6"
  service_class      = "database"
  engine_version     = "8.0"
  instance_type      = var.instance_type
  security_group_ids = var.security_group_ids
  ssh_key_name       = var.ssh_key_name
  password           = var.redis_password

  network_interface_ids        = var.network_interface_ids
  delete_interfaces_on_destroy = false
  data_volume                  = { type = "gp2", size = 64 }
}

output "service_id" {
  value = module.redis.service_id
}

output "endpoints" {
  value = module.redis.endpoints
}
