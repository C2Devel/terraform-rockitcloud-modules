terraform {
  required_providers {
    aws = {
      source = "c2devel/rockitcloud"
    }
  }
}

resource "terraform_data" "inputs" {
  input = {
    interface_ids     = ["eni-a", "eni-b", "eni-c"]
    security_group_id = "sg-new"
    password          = "MockSearchPassword123"
  }
}

module "elk" {
  source = "../.."

  name                  = "unknown-network"
  topology              = "cluster"
  engine_version        = "8.17"
  instance_type         = "c5.large"
  network_interface_ids = [for index in range(3) : terraform_data.inputs.output.interface_ids[index]]
  security_group_ids    = [terraform_data.inputs.output.security_group_id]
  data_volume           = { type = "gp2", size = 64 }
  password              = terraform_data.inputs.output.password
  allow_anonymous       = true
  monitoring            = { monitor_by = terraform_data.inputs.id }
}

output "vpc_id" {
  value = module.elk.vpc_id
}
