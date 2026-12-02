# Test fixture for tests/module.tftest.hcl. It wraps the module to pass a CIDR
# that is unknown at plan time, like the address of an Elastic IP created in
# the same apply. A test file cannot produce such a value on its own.

terraform {
  required_providers {
    aws = {
      source  = "c2devel/rockitcloud"
      version = ">= 26.2.4"
    }
  }
}

resource "terraform_data" "address" {
  input = "198.51.100.7"
}

locals {
  cidr_known_after_apply = "${terraform_data.address.output}/32"
}

module "eks" {
  source = "../.."

  name                     = "test-cluster"
  kubernetes_version       = "1.33.1"
  vpc_id                   = "vpc-test"
  subnet_ids               = ["subnet-a", "subnet-b"]
  cluster_api_access_cidrs = ["192.0.2.10/32"]

  security_group_additional_rules = {
    api_extra = {
      from_port   = 8443
      to_port     = 8443
      cidr_blocks = [local.cidr_known_after_apply]
    }
  }

  node_security_group_additional_rules = {
    ssh = {
      from_port   = 22
      to_port     = 22
      cidr_blocks = [local.cidr_known_after_apply]
    }
  }
}
