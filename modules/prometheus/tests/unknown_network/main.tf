terraform {
  required_providers {
    aws = {
      source  = "c2devel/rockitcloud"
      version = ">= 26.3.0"
    }
  }
}

resource "terraform_data" "network" {
  input = {
    vpc    = "vpc-test"
    subnet = "subnet-a"
    eni    = "eni-a"
    sg     = "sg-test"
  }
}

module "prometheus" {
  source   = "../.."
  for_each = toset(["subnet", "eni"])

  name                  = "prom-${each.key}"
  instance_type         = "c5.large"
  vpc_id                = terraform_data.network.output.vpc
  subnet_ids            = each.key == "subnet" ? [terraform_data.network.output.subnet] : []
  network_interface_ids = each.key == "eni" ? [terraform_data.network.output.eni] : []
  security_group_ids    = [terraform_data.network.output.sg]
  data_volume           = { size = 64 }
}
