terraform {
  required_version = ">= 1.5.7"

  required_providers {
    aws = {
      source  = "c2devel/rockitcloud"
      version = "~> 25.5.5"
    }
  }
}

provider "aws" {
  region = var.region
}
