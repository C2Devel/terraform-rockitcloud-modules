provider "aws" {
  region = var.region
}

module "mysql" {
  source = "../.."

  name           = "mysql-arbitrator"
  topology       = "arbitrator"
  vendor         = "mysql"
  engine_version = "8.4"

  vpc_id             = var.vpc_id
  subnet_ids         = var.subnet_ids
  security_group_ids = var.security_group_ids
  instance_type      = var.instance_type
  ssh_key_name       = var.ssh_key_name

  root_volume = { type = "gp2", size = 32 }
  data_volume = { type = "gp2", size = 64 }
}

output "service_id" {
  value = module.mysql.service_id
}
