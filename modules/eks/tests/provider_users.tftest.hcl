# ebs_user / nlb_user / cluster_autoscaler_user are ignored after creation: K2
# accepts the user name on create but returns the user ID, so the attributes
# are excluded from diffs.
# These runs apply against the mock provider and share state in order, which is
# why they live apart from the plan-only tests in module.tftest.hcl.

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
  eks_managed_node_groups  = {}
}

run "create_without_providers" {
  command = apply

  variables {
    legacy_cluster_params = {
      master_config = {
        high_availability = true
        instance_type     = "c5.large"
        volume_size       = 64
        volume_type       = "gp2"
      }
    }
  }

  assert {
    condition     = length(aws_eks_cluster.this[0].legacy_cluster_params[0].ebs_provider_config) == 0
    error_message = "The EBS provider block must not be sent when it is not configured."
  }
}

run "adding_providers_sends_configured_users" {
  command = apply

  variables {
    legacy_cluster_params = {
      master_config = {
        high_availability = true
        instance_type     = "c5.large"
        volume_size       = 64
        volume_type       = "gp2"
      }
      ebs_provider_config = {
        ebs_user = "eks user"
      }
      nlb_provider_config = {
        nlb_user = "eks user"
      }
      cluster_autoscaler_config = {
        cluster_autoscaler_user = "eks user"
      }
    }
  }

  assert {
    condition     = aws_eks_cluster.this[0].legacy_cluster_params[0].cluster_autoscaler_config[0].cluster_autoscaler_user == "eks user"
    error_message = "Adding the Cluster Autoscaler block must send the configured user, not a null left by ignore_changes."
  }

  assert {
    condition     = aws_eks_cluster.this[0].legacy_cluster_params[0].ebs_provider_config[0].ebs_user == "eks user"
    error_message = "Adding the EBS provider block must send the configured user, not a null left by ignore_changes."
  }

  assert {
    condition     = aws_eks_cluster.this[0].legacy_cluster_params[0].nlb_provider_config[0].nlb_user == "eks user"
    error_message = "Adding the NLB provider block must send the configured user, not a null left by ignore_changes."
  }
}

run "changed_users_are_ignored" {
  command = plan

  variables {
    legacy_cluster_params = {
      master_config = {
        high_availability = true
        instance_type     = "c5.large"
        volume_size       = 64
        volume_type       = "gp2"
      }
      ebs_provider_config = {
        ebs_user = "another user"
      }
      nlb_provider_config = {
        nlb_user = "another user"
      }
      cluster_autoscaler_config = {
        cluster_autoscaler_user = "another user"
      }
    }
  }

  assert {
    condition     = aws_eks_cluster.this[0].legacy_cluster_params[0].cluster_autoscaler_config[0].cluster_autoscaler_user == "eks user"
    error_message = "A changed cluster_autoscaler_user must be ignored: K2 returns the user ID, not the name sent on create."
  }

  assert {
    condition     = aws_eks_cluster.this[0].legacy_cluster_params[0].ebs_provider_config[0].ebs_user == "eks user"
    error_message = "A changed ebs_user must be ignored: K2 returns the user ID, not the name sent on create."
  }

  assert {
    condition     = aws_eks_cluster.this[0].legacy_cluster_params[0].nlb_provider_config[0].nlb_user == "eks user"
    error_message = "A changed nlb_user must be ignored: K2 returns the user ID, not the name sent on create."
  }
}
