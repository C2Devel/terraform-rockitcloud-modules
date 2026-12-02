terraform {
  required_providers {
    aws = {
      source = "c2devel/rockitcloud"
    }
  }
}

resource "terraform_data" "network" {
  input = {
    interface_ids     = ["eni-a", "eni-b", "eni-c"]
    security_group_id = "sg-new"
  }
}

module "mongodb" {
  source = "../.."

  name                  = "unknown-network"
  topology              = "replica_set"
  engine_version        = "7.0"
  instance_type         = "c5.large"
  network_interface_ids = [for index in range(3) : terraform_data.network.output.interface_ids[index]]
  security_group_ids    = [terraform_data.network.output.security_group_id]
  data_volume           = { type = "gp2", size = 64 }
}

output "vpc_id" {
  value = module.mongodb.vpc_id
}
