provider "aws" {
  region = var.region
}

module "redis" {
  source = "../.."

  name               = "redis-sentinel-3"
  topology           = "sentinel_3"
  service_class      = "database"
  engine_version     = "7.2"
  instance_type      = var.instance_type
  security_group_ids = var.security_group_ids
  ssh_key_name       = var.ssh_key_name
  password           = var.redis_password

  subnet_ids  = var.subnet_ids
  data_volume = { type = "io2", size = 64, iops = 1000 }

  monitoring = var.prometheus_id == null ? null : {
    monitor_by        = var.prometheus_id
    monitoring_labels = { app = "orders" }
  }
  logging = var.elk_id == null ? null : {
    log_to       = var.elk_id
    logging_tags = ["orders"]
  }
}

output "service_id" {
  value = module.redis.service_id
}

output "endpoints" {
  value = module.redis.endpoints
}
