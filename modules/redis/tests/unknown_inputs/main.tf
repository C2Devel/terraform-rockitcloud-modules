terraform {
  required_providers {
    aws = {
      source = "c2devel/rockitcloud"
    }
  }
}

resource "terraform_data" "network" {
  input = {
    interface_id      = "eni-new"
    security_group_id = "sg-new"
  }
}

module "redis" {
  source = "../.."

  name                  = "unknown-network"
  topology              = "standalone"
  engine_version        = "7.2"
  instance_type         = "c5.large"
  network_interface_ids = [terraform_data.network.output.interface_id]
  security_group_ids    = [terraform_data.network.output.security_group_id]
  data_volume           = { type = "gp2", size = 64 }
}

output "vpc_id" {
  value = module.redis.vpc_id
}
