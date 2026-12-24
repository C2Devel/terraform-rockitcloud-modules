# Local-only fixture: IDs, SQL names, and password are unknown during plan.
terraform {
  required_providers {
    aws = {
      source  = "c2devel/rockitcloud"
      version = ">= 26.2.4"
    }
  }
}

variable "use_interfaces" {
  type    = bool
  default = false
}

resource "terraform_data" "inputs" {
  input = {
    subnet         = "subnet-test"
    interface      = "eni-test"
    security_group = "sg-test"
    password       = "mock-password"
    user           = "app"
    database       = "app"
  }
}

module "mysql" {
  source                = "../.."
  name                  = "unknown-inputs"
  vendor                = "mysql"
  engine_version        = "8.0"
  vpc_id                = "vpc-test"
  subnet_ids            = var.use_interfaces ? [] : [terraform_data.inputs.output.subnet]
  network_interface_ids = var.use_interfaces ? [terraform_data.inputs.output.interface] : []
  security_group_ids    = [terraform_data.inputs.output.security_group]
  instance_type         = "c5.large"
  ssh_key_name          = "test-key"
  root_volume           = { type = "gp2", size = 32 }
  data_volume           = { type = "gp2", size = 64 }
  users                 = { app = { name = terraform_data.inputs.output.user } }
  user_passwords        = { app = terraform_data.inputs.output.password }
  databases             = { app = { name = terraform_data.inputs.output.database, users = { app = { privileges = ["SELECT"] } } } }
}
