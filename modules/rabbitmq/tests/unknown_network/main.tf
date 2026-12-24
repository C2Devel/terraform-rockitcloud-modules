terraform {
  required_providers {
    aws = {
      source = "c2devel/rockitcloud"
    }
  }
}

resource "terraform_data" "network" {
  input = {
    subnet_id         = "subnet-new"
    interface_ids     = ["eni-a", "eni-b", "eni-c"]
    security_group_id = "sg-new"
  }
}

module "subnet_broker" {
  source = "../.."

  name               = "subnet-broker"
  engine_version     = "4.2"
  instance_type      = "c5.large"
  subnet_ids         = [terraform_data.network.output.subnet_id]
  security_group_ids = [terraform_data.network.output.security_group_id]
  data_volume        = { type = "gp2", size = 64 }
  password           = "MockBrokerPassword123"
}

module "eni_broker" {
  source = "../.."

  name                  = "eni-broker"
  engine_version        = "4.2"
  instance_type         = "c5.large"
  network_interface_ids = [for index in range(3) : terraform_data.network.output.interface_ids[index]]
  security_group_ids    = [terraform_data.network.output.security_group_id]
  data_volume           = { type = "gp2", size = 64 }
  password              = "MockBrokerPassword123"
}
