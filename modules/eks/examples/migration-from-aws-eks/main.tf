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
  region = "ru-msk"
}

# Before:
# module "eks" {
#   source  = "terraform-aws-modules/eks/aws"
#   version = "~> 21.0"
#
#   name               = "migrated-cluster"
#   kubernetes_version = "1.33"
#   subnet_ids          = var.subnet_ids
#   vpc_id              = var.vpc_id
#   enable_irsa         = true
#   addons              = { coredns = {}, kube-proxy = {}, vpc-cni = {} }
# }

# After: retain supported AWS-style inputs and remove AWS-only integrations.
module "eks" {
  source = "../.."

  name               = "migrated-cluster"
  kubernetes_version = "1.33.1"
  subnet_ids         = var.subnet_ids
  vpc_id             = var.vpc_id

  enable_irsa = false
  addons      = {}

  endpoint_public_access_cidrs = var.cluster_api_access_cidrs

  # K2 control-plane sizing has no terraform-aws-eks equivalent.
  # Non-HA requires exactly one control-plane subnet in subnet_ids /
  # control_plane_subnet_ids. Set high_availability = true for multi-AZ HA.
  legacy_cluster_params = {
    master_config = {
      high_availability = false
      instance_type     = "c5.large"
      volume_type       = "gp2"
      volume_size       = 64
    }
  }

  eks_managed_node_groups = {
    default = {
      instance_types = ["c5.large"]
      min_size       = 1
      max_size       = 3
      desired_size   = 2
      capacity_type  = "ON_DEMAND"
    }
  }
}

variable "vpc_id" {
  type = string
}

variable "subnet_ids" {
  description = "Subnet IDs. For the non-HA master_config below, supply exactly one control-plane subnet."
  type        = list(string)
}

variable "cluster_api_access_cidrs" {
  type = list(string)
}
