terraform {
  required_version = ">= 1.5.7"

  required_providers {
    aws = {
      source  = "c2devel/rockitcloud"
      version = ">= 26.3.0"
    }
  }
}

variable "region" { type = string }
variable "instance_type" { type = string }
variable "security_group_ids" { type = list(string) }
variable "subnet_ids" { type = list(string) }
variable "ssh_key_name" {
  type    = string
  default = null
}
variable "password" {
  type      = string
  sensitive = true
  nullable  = false
}

provider "aws" {
  region = var.region
}

module "elk" {
  source = "../.."

  name               = "logs-standalone"
  topology           = "standalone"
  engine_version     = "8.17"
  instance_type      = var.instance_type
  subnet_ids         = var.subnet_ids
  security_group_ids = var.security_group_ids
  ssh_key_name       = var.ssh_key_name
  data_volume        = { size = 128 }
  password           = var.password
}

output "service_id" {
  value = module.elk.service_id
}

output "endpoints" {
  value = module.elk.endpoints
}

output "logstash_beats_addresses" {
  value = module.elk.logstash_beats_addresses
}
