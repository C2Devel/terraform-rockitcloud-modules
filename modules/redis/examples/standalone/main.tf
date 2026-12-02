provider "aws" {
  region = var.region
}

module "redis" {
  source = "../.."

  name               = "redis-standalone"
  topology           = "standalone"
  service_class      = "cacher"
  engine_version     = "7.2"
  instance_type      = var.instance_type
  security_group_ids = var.security_group_ids
  ssh_key_name       = var.ssh_key_name
  password           = var.redis_password

  subnet_ids                   = [var.subnet_id]
  delete_interfaces_on_destroy = true

  data_volume         = { type = "gp2", size = 32 }
  auto_disk_expansion = { condition_value = 70, max_size_gb = 48 }
}

output "service_id" {
  value = module.redis.service_id
}

output "endpoints" {
  value = module.redis.endpoints
}
