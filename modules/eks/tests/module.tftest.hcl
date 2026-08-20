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
  name                         = "test-cluster"
  kubernetes_version           = "1.33.1"
  vpc_id                       = "vpc-test"
  subnet_ids                   = ["subnet-a", "subnet-b"]
  endpoint_public_access_cidrs = ["192.0.2.10/32"]

  eks_managed_node_groups = {
    system = {
      instance_types = ["c5.large"]
      min_size       = 1
      max_size       = 2
      desired_size   = 1
    }
    applications = {
      instance_types = ["c5.xlarge"]
      min_size       = 1
      max_size       = 4
      desired_size   = 2
    }
  }
}

run "aws_style_interface" {
  command = plan

  assert {
    condition     = aws_eks_cluster.this[0].name == "test-cluster"
    error_message = "The AWS-style name input must configure the cluster."
  }

  assert {
    condition     = length(aws_eks_node_group.this) == 2
    error_message = "Every enabled eks_managed_node_groups entry must create one node group."
  }

  assert {
    condition     = aws_eks_node_group.this["applications"].scaling_config[0].desired_size == 2
    error_message = "Managed node group scaling settings must be preserved."
  }
}

run "compatibility_aliases" {
  command = plan

  variables {
    name               = ""
    cluster_name       = "legacy-name"
    kubernetes_version = null
    cluster_version    = "1.33.1"
  }

  assert {
    condition     = aws_eks_cluster.this[0].name == "legacy-name"
    error_message = "Legacy cluster_name must remain a supported compatibility alias."
  }
}

run "managed_node_group_defaults" {
  command = plan

  variables {
    eks_managed_node_group_defaults = {
      instance_types = ["c5.2xlarge"]
      disk_size      = 80
    }
    eks_managed_node_groups = {
      defaulted = {}
    }
  }

  assert {
    condition     = aws_eks_node_group.this["defaulted"].instance_types == tolist(["c5.2xlarge"])
    error_message = "Managed node group defaults must be merged into every group."
  }

  assert {
    condition     = aws_eks_node_group.this["defaulted"].disk_size == 80
    error_message = "Managed node group disk defaults must be preserved."
  }
}

run "reject_spot_capacity" {
  command = plan

  variables {
    eks_managed_node_groups = {
      spot = {
        capacity_type = "SPOT"
      }
    }
  }

  expect_failures = [
    var.eks_managed_node_groups,
  ]
}

run "reject_irsa" {
  command = plan

  variables {
    enable_irsa = true
  }

  expect_failures = [
    var.enable_irsa,
  ]
}

run "reject_aws_addons" {
  command = plan

  variables {
    addons = {
      coredns = {}
    }
  }

  expect_failures = [
    var.addons,
  ]
}

run "create_false_requires_no_cluster_inputs" {
  command = plan

  variables {
    create             = false
    name               = ""
    kubernetes_version = null
    vpc_id             = null
    subnet_ids         = []
  }

  assert {
    condition = (
      length(aws_eks_cluster.this) == 0 &&
      length(aws_eks_node_group.this) == 0 &&
      length(aws_security_group.cluster) == 0 &&
      length(aws_security_group.node) == 0
    )
    error_message = "create = false must disable all module-managed resources without requiring cluster inputs."
  }
}

run "disabled_node_group_is_omitted" {
  command = plan

  variables {
    eks_managed_node_groups = {
      enabled = {}
      disabled = {
        create = false
      }
    }
  }

  assert {
    condition     = length(aws_eks_node_group.this) == 1 && contains(keys(aws_eks_node_group.this), "enabled")
    error_message = "A node group with create = false must be omitted."
  }
}

run "node_group_overrides_defaults" {
  command = plan

  variables {
    eks_managed_node_group_defaults = {
      instance_types = ["c5.large"]
      disk_size      = 20
    }
    eks_managed_node_groups = {
      overridden = {
        instance_types = ["c5.4xlarge"]
        disk_size      = 100
      }
    }
  }

  assert {
    condition = (
      aws_eks_node_group.this["overridden"].instance_types == tolist(["c5.4xlarge"]) &&
      aws_eks_node_group.this["overridden"].disk_size == 100
    )
    error_message = "Per-group values must override managed node group defaults."
  }
}

run "reject_invalid_scaling_bounds" {
  command = plan

  variables {
    eks_managed_node_groups = {
      invalid = {
        min_size     = 2
        max_size     = 3
        desired_size = 1
      }
    }
  }

  expect_failures = [
    var.eks_managed_node_groups,
  ]
}

run "reject_ambiguous_update_config" {
  command = plan

  variables {
    eks_managed_node_groups = {
      invalid = {
        update_config = {
          max_unavailable            = 1
          max_unavailable_percentage = 25
        }
      }
    }
  }

  expect_failures = [
    var.eks_managed_node_groups,
  ]
}

run "reject_unsupported_launch_template" {
  command = plan

  variables {
    eks_managed_node_groups = {
      invalid = {
        launch_template_id = "lt-unsupported"
      }
    }
  }

  expect_failures = [
    var.eks_managed_node_groups,
  ]
}

run "node_group_version_aliases_are_accepted" {
  command = plan

  variables {
    eks_managed_node_groups = {
      compatible = {
        kubernetes_version = "1.33.1"
        cluster_version    = "1.33.1"
      }
    }
  }

  assert {
    condition     = contains(keys(aws_eks_node_group.this), "compatible")
    error_message = "Managed node group v20/v21 version inputs must be accepted without changing caller syntax."
  }
}

run "legacy_cluster_params_are_direct" {
  command = plan

  variables {
    eks_managed_node_groups = {}
    legacy_cluster_params = {
      master_config = {
        high_availability = true
        instance_type     = "c5.large"
        volume_size       = 64
        volume_type       = "gp2"
      }

      ingress_config = {
        instance_type = "c5.large"
        volume_size   = 32
        volume_type   = "gp2"
      }

      cluster_autoscaler_config = {
        cluster_autoscaler_required = false
        cluster_autoscaler_user     = "autoscaler"
      }

      user_data_config = {
        user_data              = "#cloud-config"
        user_data_content_type = "cloud-config"
      }
    }
    cluster_remote_access = {
      ec2_ssh_key = "cluster-key"
    }
    pod_ipv4_cidr = "10.244.0.0/16"
    role_arn      = "arn:aws:iam::123456789012:role/eks-service"
  }

  assert {
    condition = (
      !aws_eks_cluster.this[0].legacy_cluster_params[0].cluster_autoscaler_config[0].cluster_autoscaler_required &&
      aws_eks_cluster.this[0].legacy_cluster_params[0].master_config[0].high_availability &&
      aws_eks_cluster.this[0].legacy_cluster_params[0].user_data_config[0].user_data == "#cloud-config" &&
      aws_eks_cluster.this[0].legacy_cluster_params[0].ingress_config[0].instance_type == "c5.large"
    )
    error_message = "legacy_cluster_params must map directly to the provider schema."
  }

  assert {
    condition = (
      aws_eks_cluster.this[0].kubernetes_network_config[0].pod_ipv4_cidr == "10.244.0.0/16" &&
      aws_eks_cluster.this[0].remote_access_config[0].ec2_ssh_key == "cluster-key" &&
      aws_eks_cluster.this[0].role_arn == "arn:aws:iam::123456789012:role/eks-service"
    )
    error_message = "K2 pod networking, remote access, and service role must be wired to provider fields."
  }
}

run "non_ha_rejects_multiple_control_plane_subnets" {
  command = plan

  variables {
    subnet_ids = ["subnet-a", "subnet-b"]
    legacy_cluster_params = {
      master_config = {
        high_availability = false
        instance_type     = "c5.large"
        volume_size       = 64
        volume_type       = "gp2"
      }
    }
  }

  expect_failures = [
    aws_eks_cluster.this,
  ]
}

run "non_ha_accepts_single_control_plane_subnet" {
  command = plan

  variables {
    subnet_ids = ["subnet-a"]
    legacy_cluster_params = {
      master_config = {
        high_availability = false
        instance_type     = "c5.large"
        volume_size       = 64
        volume_type       = "gp2"
      }
    }
  }

  assert {
    condition     = length(aws_eks_cluster.this[0].vpc_config[0].subnet_ids) == 1
    error_message = "Non-HA clusters must plan with exactly one control-plane subnet."
  }
}

run "v20_cluster_aliases" {
  command = plan

  variables {
    name                                    = ""
    cluster_name                            = "v20-cluster"
    kubernetes_version                      = null
    cluster_version                         = "1.33.1"
    ip_family                               = null
    cluster_ip_family                       = "ipv4"
    service_ipv4_cidr                       = null
    cluster_service_ipv4_cidr               = "10.97.0.0/16"
    additional_security_group_ids           = null
    cluster_additional_security_group_ids   = ["sg-additional"]
    endpoint_public_access_cidrs            = null
    cluster_endpoint_public_access_cidrs    = ["192.0.2.20/32"]
    create_security_group                   = null
    create_cluster_security_group           = true
    security_group_name                     = null
    cluster_security_group_name             = "v20-cluster-sg"
    security_group_use_name_prefix          = null
    cluster_security_group_use_name_prefix  = false
    security_group_description              = null
    cluster_security_group_description      = "v20 cluster security group"
    security_group_tags                     = null
    cluster_security_group_tags             = { Syntax = "v20" }
    security_group_additional_rules         = null
    cluster_security_group_additional_rules = {}
    timeouts                                = null
    cluster_timeouts                        = { create = "45m" }
    eks_managed_node_groups                 = {}
  }

  assert {
    condition = (
      aws_eks_cluster.this[0].name == "v20-cluster" &&
      aws_eks_cluster.this[0].version == "1.33.1" &&
      aws_eks_cluster.this[0].kubernetes_network_config[0].ip_family == "ipv4" &&
      aws_eks_cluster.this[0].kubernetes_network_config[0].service_ipv4_cidr == "10.97.0.0/16" &&
      aws_security_group.cluster[0].name == "v20-cluster-sg"
    )
    error_message = "v20 cluster aliases must produce the same resource configuration as v21 inputs."
  }
}

run "reject_conflicting_v20_v21_aliases" {
  command = plan

  variables {
    name                    = "v21-name"
    cluster_name            = "v20-name"
    eks_managed_node_groups = {}
  }

  expect_failures = [
    aws_eks_cluster.this[0],
  ]
}

run "reject_min_size_zero" {
  command = plan

  variables {
    eks_managed_node_groups = {
      invalid = {
        min_size     = 0
        max_size     = 1
        desired_size = 1
      }
    }
  }

  expect_failures = [
    var.eks_managed_node_groups,
  ]
}

run "reject_empty_instance_types" {
  command = plan

  variables {
    eks_managed_node_groups = {
      invalid = {
        instance_types = []
      }
    }
  }

  expect_failures = [
    var.eks_managed_node_groups,
  ]
}

run "kubernetes_prefixed_labels_are_accepted" {
  command = plan

  variables {
    eks_managed_node_groups = {
      labelled = {
        labels = {
          "example.k2.cloud/workload" = "applications"
        }
      }
    }
  }

  assert {
    condition     = aws_eks_node_group.this["labelled"].labels["example.k2.cloud/workload"] == "applications"
    error_message = "Kubernetes DNS-prefixed labels must be accepted."
  }
}

run "reject_overlong_label_value" {
  command = plan

  variables {
    eks_managed_node_groups = {
      invalid = {
        labels = {
          workload = "abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijkl"
        }
      }
    }
  }

  expect_failures = [
    var.eks_managed_node_groups,
  ]
}

run "security_group_outputs_are_unambiguous" {
  command = apply

  assert {
    condition = (
      output.module_cluster_security_group_id == "sg-mocked" &&
      output.cluster_security_group_id == output.module_cluster_security_group_id &&
      output.k2_primary_security_group_id == "sg-k2-primary" &&
      contains(output.cluster_attached_security_group_ids, "sg-mocked") &&
      contains(output.cluster_all_security_group_ids, "sg-mocked") &&
      contains(output.cluster_all_security_group_ids, "sg-k2-primary")
    )
    error_message = "Security group outputs must distinguish module, attached, and K2 primary security groups."
  }
}

run "multiple_api_cidrs_create_separate_rules" {
  command = plan

  variables {
    endpoint_public_access_cidrs = ["172.31.0.0/16", "203.0.113.10/32"]
    eks_managed_node_groups      = {}
  }

  assert {
    condition = (
      length(aws_security_group_rule.cluster_api) == 2 &&
      aws_security_group_rule.cluster_api["172.31.0.0/16"].cidr_blocks == tolist(["172.31.0.0/16"]) &&
      aws_security_group_rule.cluster_api["203.0.113.10/32"].cidr_blocks == tolist(["203.0.113.10/32"])
    )
    error_message = "Each public API CIDR must become its own security group rule."
  }
}

run "empty_api_cidrs_are_rejected" {
  command = plan

  variables {
    endpoint_public_access_cidrs = []
    eks_managed_node_groups      = {}
  }

  expect_failures = [
    var.endpoint_public_access_cidrs,
  ]
}

run "missing_api_cidrs_are_rejected" {
  command = plan

  variables {
    endpoint_public_access_cidrs         = null
    cluster_endpoint_public_access_cidrs = null
    eks_managed_node_groups              = {}
  }

  expect_failures = [
    aws_eks_cluster.this,
  ]
}

run "disabled_ingress_block_is_omitted" {
  command = plan

  variables {
    eks_managed_node_groups = {}
    legacy_cluster_params = {
      master_config = {
        high_availability = true
        instance_type     = "c5.large"
        volume_size       = 64
        volume_type       = "gp2"
      }
      ingress_config = {
        ingress_required = false
        instance_type    = "c5.large"
        volume_size      = 32
        volume_type      = "gp2"
      }
    }
  }

  assert {
    condition     = length(aws_eks_cluster.this[0].legacy_cluster_params[0].ingress_config) == 0
    error_message = "ingress_required = false must omit ingress_config from the provider payload."
  }
}

run "existing_security_groups_are_reused" {
  command = plan

  variables {
    vpc_id                       = null
    create_security_group        = false
    security_group_id            = "sg-existing-cluster"
    create_node_security_group   = false
    node_security_group_id       = "sg-existing-node"
    endpoint_public_access_cidrs = ["203.0.113.10/32"]
    eks_managed_node_groups      = {}
  }

  assert {
    condition = (
      length(aws_security_group.cluster) == 0 &&
      length(aws_security_group.node) == 0 &&
      contains(aws_eks_cluster.this[0].vpc_config[0].security_group_ids, "sg-existing-cluster") &&
      contains(aws_eks_cluster.this[0].vpc_config[0].security_group_ids, "sg-existing-node") &&
      aws_security_group_rule.cluster_api["203.0.113.10/32"].security_group_id == "sg-existing-cluster"
    )
    error_message = "Existing cluster and node security groups must be attached without creating new groups."
  }
}

run "node_group_remote_access_source_sgs" {
  command = plan

  variables {
    eks_managed_node_groups = {
      general = {
        instance_types = ["c5.large"]
        min_size       = 1
        max_size       = 2
        desired_size   = 1
        remote_access = {
          ec2_ssh_key               = "worker-key"
          source_security_group_ids = ["sg-bastion"]
        }
      }
    }
  }

  assert {
    condition = (
      aws_eks_node_group.this["general"].remote_access[0].ec2_ssh_key == "worker-key" &&
      aws_eks_node_group.this["general"].remote_access[0].source_security_group_ids == toset(["sg-bastion"])
    )
    error_message = "Node group remote_access must pass the key pair name and source security group IDs to the provider."
  }
}
