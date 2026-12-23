module "eks" {
  source = "../.."

  name               = "complete-rockitcloud-eks"
  kubernetes_version = "1.33.1"
  vpc_id             = aws_vpc.this.id
  # HA control plane: prefer one subnet per AZ when the region has multiple AZs.
  subnet_ids = aws_subnet.this[*].id

  cluster_api_access_cidrs = var.cluster_api_access_cidrs

  legacy_cluster_params = {
    master_config = {
      high_availability = true
      instance_type     = "c5.2large"
      volume_type       = "gp2"
      volume_size       = 64
    }
  }

  eks_managed_node_group_defaults = {
    instance_types = ["c5.large"]
    disk_size      = 40
  }

  eks_managed_node_groups = {
    system = {
      min_size     = 1
      max_size     = 2
      desired_size = 1
      labels = {
        workload = "system"
      }
    }

    applications = {
      min_size     = 1
      max_size     = 4
      desired_size = 2
      labels = {
        workload = "applications"
      }
      taints = {
        dedicated = {
          key    = "dedicated"
          value  = "applications"
          effect = "NO_SCHEDULE"
        }
      }
    }
  }

  tags = {
    Environment = "example"
  }

  depends_on = [
    aws_nat_gateway.this,
    aws_route_table_association.this,
  ]
}
