terraform {
  required_version = ">= 1.5.7"

  required_providers {
    aws = {
      source  = "c2devel/rockitcloud"
      version = ">= 26.2.4"
    }
  }
}

provider "aws" {
  region = var.region
}
