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
variable "vpc_id" { type = string }
variable "subnet_id" { type = string }
variable "security_group_ids" { type = list(string) }
variable "instance_type" { type = string }
variable "ssh_key_name" {
  type    = string
  default = null
}

provider "aws" {
  region = var.region
}

module "prometheus" {
  source = "../.."

  name               = "prom-platform"
  instance_type      = var.instance_type
  vpc_id             = var.vpc_id
  subnet_ids         = [var.subnet_id]
  security_group_ids = var.security_group_ids
  ssh_key_name       = var.ssh_key_name

  data_volume = { size = 64 }
  auto_disk_expansion = {
    max_size_gb     = 128
    condition_value = 80
  }
}

output "service_id" {
  value = module.prometheus.service_id
}

output "endpoints" {
  value = module.prometheus.endpoints
}

output "instances" {
  value = module.prometheus.instances
}

output "prometheus_endpoints" {
  value = module.prometheus.prometheus_endpoints
}

output "alertmanager_endpoints" {
  value = module.prometheus.alertmanager_endpoints
}

output "grafana_endpoints" {
  value = module.prometheus.grafana_endpoints
}
