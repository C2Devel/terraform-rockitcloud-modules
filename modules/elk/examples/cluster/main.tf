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
variable "prometheus_service_id" { type = string }

provider "aws" {
  region = var.region
}

module "elk" {
  source = "../.."

  name               = "logs-cluster"
  topology           = "cluster"
  engine_version     = "8.17"
  instance_type      = var.instance_type
  subnet_ids         = var.subnet_ids
  security_group_ids = var.security_group_ids
  ssh_key_name       = var.ssh_key_name
  data_volume        = { size = 128 }
  password           = var.password

  node_count          = 3
  auto_disk_expansion = { condition_value = 80, max_size_gb = 256 }
  monitoring = {
    monitor_by        = var.prometheus_service_id
    monitoring_labels = { team = "platform" }
  }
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
