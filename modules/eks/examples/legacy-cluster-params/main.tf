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

variable "region" {
  description = "K2 Cloud region."
  type        = string
  default     = "ru-msk"
}

variable "vpc_id" {
  description = "Existing VPC ID."
  type        = string
}

variable "subnet_ids" {
  description = "Existing subnet IDs for the control plane and node groups. This non-HA example requires exactly one control-plane subnet."
  type        = list(string)
}

variable "cluster_api_access_cidrs" {
  description = "Trusted CIDRs allowed to reach the Kubernetes API."
  type        = list(string)
}

variable "ebs_user_name" {
  description = "Name of the K2 user for the EBS provider, as shown in the console (for example \"eks user\"). K2 rejects the user login and the user ID."
  type        = string
}

variable "cluster_autoscaler_user_name" {
  description = "Name of the K2 user for the Cluster Autoscaler, as shown in the console."
  type        = string
}

module "eks" {
  source = "../.."

  name               = "legacy-params-example"
  kubernetes_version = "1.33.1"
  vpc_id             = var.vpc_id
  subnet_ids         = var.subnet_ids

  cluster_api_access_cidrs = var.cluster_api_access_cidrs
  pod_ipv4_cidr            = "10.244.0.0/16"

  legacy_cluster_params = {
    master_config = {
      high_availability = false
      instance_type     = "c5.2large"
      volume_type       = "gp2"
      volume_size       = 64
    }

    ingress_config = {
      instance_type = "c5.large"
      volume_type   = "gp2"
      volume_size   = 32
    }

    ebs_provider_config = {
      ebs_user = var.ebs_user_name
    }

    cluster_autoscaler_config = {
      cluster_autoscaler_required = true
      cluster_autoscaler_user     = var.cluster_autoscaler_user_name
    }

    user_data_config = {
      user_data              = "#cloud-config\nwrite_files:\n  - path: /etc/k2-example\n    content: enabled\n"
      user_data_content_type = "cloud-config"
    }
  }

  eks_managed_node_groups = {
    system = {
      instance_types = ["c5.large"]
      min_size       = 1
      max_size       = 2
      desired_size   = 1
    }
  }
}

output "cluster_kubeconfig" {
  description = "Certificate-based K2 kubeconfig."
  value       = module.eks.cluster_kubeconfig
  sensitive   = true
}
