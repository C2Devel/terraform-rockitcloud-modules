# With the K2 Cluster Autoscaler enabled, desired_size is used only when the
# node group is created: the autoscaler changes it afterwards. These runs apply
# against the mock provider and share state in order, which is why they live
# apart from the plan-only tests in module.tftest.hcl.

mock_provider "aws" {
  mock_resource "aws_security_group" {
    defaults = {
      id  = "sg-mocked"
      arn = "sg-mocked"
    }
  }

  mock_resource "aws_eks_cluster" {
    defaults = {
      arn              = "eks-cluster-mocked"
      platform_version = "k2"
      status           = "READY"
      vpc_config = {
        cluster_security_group_id = "sg-k2-primary"
      }
    }
  }

  mock_resource "aws_eks_node_group" {
    defaults = {
      arn     = "eks-node-group-mocked"
      status  = "ACTIVE"
      version = null
    }
  }

  mock_data "aws_eks_cluster_kubeconfig" {
    defaults = {
      kubeconfig = "mock-kubeconfig"
    }
  }
}

variables {
  name                     = "test-cluster"
  kubernetes_version       = "1.33.1"
  vpc_id                   = "vpc-test"
  subnet_ids               = ["subnet-a", "subnet-b"]
  cluster_api_access_cidrs = ["192.0.2.10/32"]

  legacy_cluster_params = {
    master_config = {
      high_availability = true
      instance_type     = "c5.2large"
      volume_size       = 64
      volume_type       = "gp2"
    }
    cluster_autoscaler_config = {
      cluster_autoscaler_user = "eks user"
    }
  }
}

run "create_with_autoscaler" {
  command = apply

  variables {
    eks_managed_node_groups = {
      general = {
        min_size     = 1
        max_size     = 3
        desired_size = 2
      }
    }
  }

  assert {
    condition     = aws_eks_node_group.autoscaled["general"].scaling_config[0].desired_size == 2
    error_message = "desired_size must be sent when the node group is created."
  }
}

run "changed_desired_size_is_ignored" {
  command = plan

  variables {
    eks_managed_node_groups = {
      general = {
        min_size     = 1
        max_size     = 5
        desired_size = 4
      }
    }
  }

  assert {
    condition     = aws_eks_node_group.autoscaled["general"].scaling_config[0].desired_size == 2
    error_message = "A changed desired_size must be ignored: the Cluster Autoscaler owns the node group size."
  }

  assert {
    condition     = aws_eks_node_group.autoscaled["general"].scaling_config[0].max_size == 5
    error_message = "min_size and max_size must still be updated: they are the autoscaler bounds."
  }
}
