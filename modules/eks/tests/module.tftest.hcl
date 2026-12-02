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

run "node_group_defaults_accept_null_attributes" {
  command = plan

  variables {
    eks_managed_node_group_defaults = {
      subnet_ids = null
      min_size   = null
      labels     = null
      taints     = null
    }
    eks_managed_node_groups = { general = {} }
  }

  assert {
    condition = (
      aws_eks_node_group.this["general"].subnet_ids == toset(["subnet-a", "subnet-b"]) &&
      aws_eks_node_group.this["general"].scaling_config[0].desired_size == 1
    )
    error_message = "Null shared defaults must behave like omitted per-group attributes."
  }
}

run "null_node_group_defaults_are_omitted" {
  command = plan

  variables {
    eks_managed_node_group_defaults = null
    eks_managed_node_groups         = { general = {} }
  }

  assert {
    condition     = aws_eks_node_group.this["general"].scaling_config[0].desired_size == 1
    error_message = "A null defaults object must use the built-in defaults."
  }
}

run "node_group_defaults_accept_partial_update_config" {
  command = plan

  variables {
    eks_managed_node_group_defaults = {
      update_config = { max_unavailable = 1 }
    }
    eks_managed_node_groups = { general = {} }
  }

  assert {
    condition     = aws_eks_node_group.this["general"].update_config[0].max_unavailable == 1
    error_message = "Shared update_config must accept a single unavailable limit."
  }
}

run "autoscaled_defaults_accept_taint_without_value" {
  command = plan

  variables {
    legacy_cluster_params = {
      master_config = {
        high_availability = true
        instance_type     = "c5.2large"
        volume_size       = 64
        volume_type       = "gp2"
      }
      cluster_autoscaler_config = {}
    }
    eks_managed_node_group_defaults = {
      taints        = { dedicated = { key = "dedicated", effect = "NO_SCHEDULE" } }
      update_config = { max_unavailable_percentage = 50 }
    }
    eks_managed_node_groups = { general = {} }
  }

  assert {
    condition = (
      length(aws_eks_node_group.autoscaled["general"].taint) == 1 &&
      aws_eks_node_group.autoscaled["general"].update_config[0].max_unavailable_percentage == 50
    )
    error_message = "Autoscaled groups must accept omitted nested optional attributes in shared defaults."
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

run "non_ha_accepts_control_plane_subnet_override" {
  command = plan

  variables {
    subnet_ids               = ["subnet-a", "subnet-b"]
    control_plane_subnet_ids = ["subnet-master"]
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
    condition = (
      aws_eks_cluster.this[0].vpc_config[0].subnet_ids == toset(["subnet-master"]) &&
      aws_eks_node_group.this["system"].subnet_ids == toset(["subnet-a", "subnet-b"])
    )
    error_message = "A single control_plane_subnet_ids entry must satisfy non-HA while node groups keep subnet_ids."
  }
}

run "non_ha_rejects_multiple_control_plane_subnet_overrides" {
  command = plan

  variables {
    subnet_ids               = ["subnet-a"]
    control_plane_subnet_ids = ["subnet-master-a", "subnet-master-b"]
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
    cluster_api_access_cidrs                = ["192.0.2.20/32"]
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

run "desired_size_defaults_to_minimum_above_one" {
  command = plan

  variables {
    eks_managed_node_group_defaults = { min_size = 2 }
    eks_managed_node_groups = {
      system = { max_size = 4 }
    }
  }

  assert {
    condition     = aws_eks_node_group.this["system"].scaling_config[0].desired_size == 2
    error_message = "An omitted desired size must respect the effective minimum size."
  }
}

run "scale_to_zero_is_accepted" {
  command = plan

  variables {
    eks_managed_node_groups = {
      batch = {
        min_size     = 0
        max_size     = 1
        desired_size = 0
      }
    }
  }

  assert {
    condition = (
      aws_eks_node_group.this["batch"].scaling_config[0].min_size == 0 &&
      aws_eks_node_group.this["batch"].scaling_config[0].desired_size == 0
    )
    error_message = "min_size and desired_size of 0 must be accepted: K2 supports scaling a node group to zero."
  }
}

run "reject_negative_min_size" {
  command = plan

  variables {
    eks_managed_node_groups = {
      invalid = {
        min_size     = -1
        max_size     = 1
        desired_size = 0
      }
    }
  }

  expect_failures = [
    var.eks_managed_node_groups,
  ]
}

run "reject_max_size_zero" {
  command = plan

  variables {
    eks_managed_node_groups = {
      invalid = {
        min_size     = 0
        max_size     = 0
        desired_size = 0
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
    cluster_api_access_cidrs = ["172.31.0.0/16", "203.0.113.10/32"]
    eks_managed_node_groups  = {}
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

run "additional_rule_single_cidr_keeps_key" {
  command = plan

  variables {
    eks_managed_node_groups = {}
    node_security_group_additional_rules = {
      ssh = {
        from_port   = 22
        to_port     = 22
        cidr_blocks = ["203.0.113.10/32"]
      }
    }
  }

  assert {
    condition = (
      length(aws_security_group_rule.node_additional) == 1 &&
      aws_security_group_rule.node_additional["ssh"].cidr_blocks == tolist(["203.0.113.10/32"])
    )
    error_message = "A single-CIDR rule must keep its original map key so deployed rules keep their state address."
  }
}

run "node_additional_rule_multiple_cidrs_create_separate_rules" {
  command = plan

  variables {
    eks_managed_node_groups = {}
    node_security_group_additional_rules = {
      ssh = {
        from_port   = 22
        to_port     = 22
        cidr_blocks = ["203.0.113.10/32", "198.51.100.7/32"]
      }
    }
  }

  assert {
    condition = (
      length(aws_security_group_rule.node_additional) == 2 &&
      aws_security_group_rule.node_additional["ssh"].cidr_blocks == tolist(["203.0.113.10/32"]) &&
      aws_security_group_rule.node_additional["ssh:198.51.100.7/32"].cidr_blocks == tolist(["198.51.100.7/32"])
    )
    error_message = "Each CIDR of a node rule must become its own rule; the first CIDR keeps the rule key."
  }
}

run "cluster_additional_rule_multiple_cidrs_create_separate_rules" {
  command = plan

  variables {
    eks_managed_node_groups = {}
    security_group_additional_rules = {
      api_extra = {
        from_port   = 8443
        to_port     = 8443
        cidr_blocks = ["203.0.113.10/32", "198.51.100.7/32"]
      }
    }
  }

  assert {
    condition = (
      length(aws_security_group_rule.cluster_additional) == 2 &&
      aws_security_group_rule.cluster_additional["api_extra"].cidr_blocks == tolist(["203.0.113.10/32"]) &&
      aws_security_group_rule.cluster_additional["api_extra:198.51.100.7/32"].cidr_blocks == tolist(["198.51.100.7/32"])
    )
    error_message = "Each CIDR of a cluster rule must become its own rule; the first CIDR keeps the rule key."
  }
}

run "additional_rule_repeated_cidr_creates_one_rule" {
  command = plan

  variables {
    eks_managed_node_groups = {}
    node_security_group_additional_rules = {
      ssh = {
        from_port   = 22
        to_port     = 22
        cidr_blocks = ["203.0.113.10/32", "203.0.113.10/32"]
      }
    }
  }

  assert {
    condition = (
      length(aws_security_group_rule.node_additional) == 1 &&
      aws_security_group_rule.node_additional["ssh"].cidr_blocks == tolist(["203.0.113.10/32"])
    )
    error_message = "A CIDR repeated in one rule must produce a single rule under the rule key."
  }
}

# A single CIDR that is known only after apply must still plan: the rule keeps
# a static key. The fixture supplies such a value for a cluster and a node rule;
# the run passes when the plan succeeds.
run "additional_rule_single_cidr_known_after_apply" {
  command = plan

  module {
    source = "./tests/unknown_cidr"
  }
}

run "additional_rule_with_source_group_is_not_expanded" {
  command = plan

  variables {
    eks_managed_node_groups = {}
    node_security_group_additional_rules = {
      from_cluster = {
        from_port                     = 9090
        to_port                       = 9090
        source_cluster_security_group = true
        cidr_blocks                   = ["203.0.113.10/32", "198.51.100.7/32"]
      }
    }
  }

  assert {
    condition = (
      length(aws_security_group_rule.node_additional) == 1 &&
      contains(keys(aws_security_group_rule.node_additional), "from_cluster")
    )
    error_message = "A rule sourced from a security group ignores cidr_blocks and must not be expanded."
  }
}

run "empty_api_cidrs_are_rejected" {
  command = plan

  variables {
    cluster_api_access_cidrs = []
    eks_managed_node_groups  = {}
  }

  expect_failures = [
    var.cluster_api_access_cidrs,
  ]
}

run "missing_api_cidrs_are_rejected" {
  command = plan

  variables {
    cluster_api_access_cidrs = null
    eks_managed_node_groups  = {}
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

run "integrated_service_volume_types_are_accepted" {
  command = plan

  variables {
    # The docker registry requires a single-master cluster.
    subnet_ids              = ["subnet-a"]
    eks_managed_node_groups = {}
    legacy_cluster_params = {
      master_config = {
        high_availability = false
        instance_type     = "c5.large"
        volume_size       = 64
        volume_type       = "gp2"
      }
      ingress_config = {
        instance_type = "c5.large"
        volume_size   = 32
        volume_type   = "st3"
      }
      docker_registry_config = {
        volume_size = 32
        volume_type = "io2"
      }
    }
  }

  assert {
    condition = (
      aws_eks_cluster.this[0].legacy_cluster_params[0].ingress_config[0].volume_type == "st3" &&
      aws_eks_cluster.this[0].legacy_cluster_params[0].docker_registry_config[0].volume_type == "io2"
    )
    error_message = "Volume types documented by the K2 API must be accepted."
  }
}

run "reject_unknown_ingress_volume_type" {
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
        volume_type   = "gp3"
      }
    }
  }

  expect_failures = [var.legacy_cluster_params]
}

run "reject_unknown_docker_registry_volume_type" {
  command = plan

  variables {
    subnet_ids              = ["subnet-a"]
    eks_managed_node_groups = {}
    legacy_cluster_params = {
      master_config = {
        high_availability = false
        instance_type     = "c5.large"
        volume_size       = 64
        volume_type       = "gp2"
      }
      docker_registry_config = {
        volume_size = 32
        volume_type = "standard"
      }
    }
  }

  expect_failures = [var.legacy_cluster_params]
}

run "reject_docker_registry_on_ha_cluster" {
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
      docker_registry_config = {
        volume_size = 32
        volume_type = "gp2"
      }
    }
  }

  expect_failures = [aws_eks_cluster.this[0]]
}

run "reject_null_master_config" {
  command = plan
  variables {
    eks_managed_node_groups = {}
    legacy_cluster_params   = { master_config = null }
  }
  expect_failures = [var.legacy_cluster_params]
}

run "omit_legacy_cluster_params" {
  command = plan
  variables {
    legacy_cluster_params = null
  }
  assert {
    condition     = local.legacy_cluster_params == null
    error_message = "Omitted legacy_cluster_params must remain null."
  }
}

run "disabled_docker_registry_is_allowed_on_ha_cluster" {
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
      docker_registry_config = {
        docker_registry_required = false
        volume_size              = 32
        volume_type              = "gp2"
      }
    }
  }

  assert {
    condition     = length(aws_eks_cluster.this[0].legacy_cluster_params[0].docker_registry_config) == 0
    error_message = "A disabled docker registry must not be sent and must not block an HA cluster."
  }
}

run "kubernetes_taints_are_accepted" {
  command = plan

  variables {
    eks_managed_node_groups = {
      general = {
        taints = {
          prefixed = {
            key    = "example.com/my_key"
            value  = "v"
            effect = "PREFER_NO_SCHEDULE"
          }
          no_value = {
            key    = "dedicated"
            effect = "NO_SCHEDULE"
          }
        }
      }
    }
  }

  assert {
    condition     = length(aws_eks_node_group.this["general"].taint) == 2
    error_message = "Taints valid in Kubernetes must be accepted, including '_' in a prefixed key."
  }
}

run "reject_taint_value_with_leading_dash" {
  command = plan

  variables {
    eks_managed_node_groups = {
      general = {
        taints = {
          probe = {
            key    = "probe"
            value  = "-v"
            effect = "PREFER_NO_SCHEDULE"
          }
        }
      }
    }
  }

  expect_failures = [aws_eks_node_group.this]
}

run "reject_taint_key_with_leading_dash" {
  command = plan

  variables {
    eks_managed_node_groups = {
      general = {
        taints = {
          probe = {
            key    = "-probe"
            value  = "v"
            effect = "PREFER_NO_SCHEDULE"
          }
        }
      }
    }
  }

  expect_failures = [aws_eks_node_group.this]
}

run "default_placement_config_is_omitted" {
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
      placement_config = {
        tenancy  = "default"
        affinity = "default"
      }
    }
  }

  assert {
    condition     = local.legacy_cluster_params.placement_config == null
    error_message = "An all-default placement_config must be omitted: the provider does not read it back and would replace the cluster on every apply."
  }
}

run "empty_placement_config_is_omitted" {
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
      placement_config = {}
    }
  }

  assert {
    condition     = local.legacy_cluster_params.placement_config == null
    error_message = "placement_config with only the default tenancy must be omitted."
  }
}

run "dedicated_host_placement_config_is_sent" {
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
      placement_config = {
        tenancy  = "host"
        affinity = "host"
        host_id  = "h-12345678"
      }
    }
  }

  assert {
    condition = (
      aws_eks_cluster.this[0].legacy_cluster_params[0].placement_config[0].tenancy == "host" &&
      aws_eks_cluster.this[0].legacy_cluster_params[0].placement_config[0].affinity == "host" &&
      aws_eks_cluster.this[0].legacy_cluster_params[0].placement_config[0].host_id == "h-12345678"
    )
    error_message = "A dedicated-host placement_config must reach the provider unchanged."
  }
}

run "existing_security_groups_are_reused" {
  command = plan

  variables {
    vpc_id                     = null
    create_security_group      = false
    security_group_id          = "sg-existing-cluster"
    create_node_security_group = false
    node_security_group_id     = "sg-existing-node"
    cluster_api_access_cidrs   = ["203.0.113.10/32"]
    eks_managed_node_groups    = {}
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

run "node_security_group_requires_vpc_with_external_cluster_group" {
  command = plan

  variables {
    create_security_group = false
    security_group_id     = "sg-existing-cluster"
    vpc_id                = null
  }

  expect_failures = [aws_eks_cluster.this]
}

run "reject_same_existing_cluster_and_node_security_group" {
  command = plan

  variables {
    create_security_group      = false
    security_group_id          = "sg-shared"
    create_node_security_group = false
    node_security_group_id     = "sg-shared"
  }

  expect_failures = [aws_eks_cluster.this]
}

run "reject_cluster_rule_key_collision" {
  command = plan

  variables {
    security_group_additional_rules = {
      api = {
        from_port   = 8443
        to_port     = 8443
        cidr_blocks = ["192.0.2.1/32", "192.0.2.2/32"]
      }
      "api:192.0.2.2/32" = {
        from_port   = 9443
        to_port     = 9443
        cidr_blocks = ["198.51.100.1/32"]
      }
    }
  }

  expect_failures = [aws_eks_cluster.this]
}

run "reject_node_rule_key_collision" {
  command = plan

  variables {
    node_security_group_additional_rules = {
      ssh = {
        from_port   = 22
        to_port     = 22
        cidr_blocks = ["192.0.2.1/32", "192.0.2.2/32"]
      }
      "ssh:192.0.2.2/32" = {
        from_port   = 2222
        to_port     = 2222
        cidr_blocks = ["198.51.100.1/32"]
      }
    }
  }

  expect_failures = [aws_eks_cluster.this]
}

run "node_group_remote_access_key_name" {
  command = plan

  variables {
    eks_managed_node_groups = {
      general = {
        instance_types = ["c5.large"]
        min_size       = 1
        max_size       = 2
        desired_size   = 1
        remote_access = {
          ec2_ssh_key = "worker-key"
        }
      }
    }
  }

  assert {
    condition = (
      aws_eks_node_group.this["general"].remote_access[0].ec2_ssh_key == "worker-key" &&
      try(length(aws_eks_node_group.this["general"].remote_access[0].source_security_group_ids), 0) == 0
    )
    error_message = "Node group remote_access must pass the key pair name and must not send source security group IDs, which the K2 API rejects."
  }
}

run "reject_node_group_remote_access_source_sgs" {
  command = plan

  variables {
    eks_managed_node_groups = {
      invalid = {
        remote_access = {
          ec2_ssh_key               = "worker-key"
          source_security_group_ids = ["sg-bastion"]
        }
      }
    }
  }

  expect_failures = [
    var.eks_managed_node_groups,
  ]
}

run "reject_node_group_defaults_remote_access_source_sgs" {
  command = plan

  variables {
    eks_managed_node_group_defaults = {
      remote_access = {
        ec2_ssh_key               = "worker-key"
        source_security_group_ids = ["sg-bastion"]
      }
    }
    eks_managed_node_groups = {
      general = {}
    }
  }

  expect_failures = [
    aws_eks_node_group.this,
  ]
}

run "security_groups_do_not_carry_cluster_discovery_tag" {
  command = plan

  variables {
    tags = {
      Environment                          = "test"
      "kubernetes.io/cluster/test-cluster" = "shared"
    }
  }

  assert {
    condition = (
      !contains(keys(aws_security_group.cluster[0].tags), "kubernetes.io/cluster/test-cluster") &&
      !contains(keys(aws_security_group.node[0].tags), "kubernetes.io/cluster/test-cluster")
    )
    error_message = "Module security groups must not carry the cluster discovery tag: K2 tags its primary security group, and the load balancer controller needs exactly one tagged group per node."
  }

  assert {
    condition = (
      aws_security_group.cluster[0].tags["Environment"] == "test" &&
      aws_security_group.node[0].tags["Environment"] == "test"
    )
    error_message = "Other common tags must still reach the module security groups."
  }

  assert {
    condition     = aws_eks_cluster.this[0].tags["kubernetes.io/cluster/test-cluster"] == "shared"
    error_message = "The cluster itself must keep the cluster discovery tag."
  }
}

run "explicit_security_group_tags_are_kept" {
  command = plan

  variables {
    security_group_tags = {
      "kubernetes.io/cluster/test-cluster" = "owned"
    }
  }

  assert {
    condition     = aws_security_group.cluster[0].tags["kubernetes.io/cluster/test-cluster"] == "owned"
    error_message = "An explicitly requested security group tag must be applied as given."
  }
}

run "autoscaler_uses_autoscaled_node_groups" {
  command = plan

  variables {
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

  assert {
    condition = (
      length(aws_eks_node_group.this) == 0 &&
      length(aws_eks_node_group.autoscaled) == 2 &&
      aws_eks_node_group.autoscaled["applications"].scaling_config[0].desired_size == 2
    )
    error_message = "With the Cluster Autoscaler enabled, node groups must come from aws_eks_node_group.autoscaled, which ignores desired_size after creation."
  }

  assert {
    condition     = length(output.eks_managed_node_groups) == 2
    error_message = "The eks_managed_node_groups output must include autoscaled node groups."
  }
}

run "disabled_autoscaler_keeps_terraform_managed_size" {
  command = plan

  variables {
    legacy_cluster_params = {
      master_config = {
        high_availability = true
        instance_type     = "c5.2large"
        volume_size       = 64
        volume_type       = "gp2"
      }
      cluster_autoscaler_config = {
        cluster_autoscaler_required = false
      }
    }
  }

  assert {
    condition     = length(aws_eks_node_group.this) == 2 && length(aws_eks_node_group.autoscaled) == 0
    error_message = "With cluster_autoscaler_required = false, Terraform must keep managing the node group size."
  }
}

run "autoscaled_node_groups_are_validated" {
  command = plan

  variables {
    legacy_cluster_params = {
      master_config = {
        high_availability = true
        instance_type     = "c5.2large"
        volume_size       = 64
        volume_type       = "gp2"
      }
      cluster_autoscaler_config = {}
    }
    eks_managed_node_groups = {
      general = {
        capacity_type = "ON_DEMAND"
        taints = {
          probe = {
            key    = "probe"
            value  = "-v"
            effect = "PREFER_NO_SCHEDULE"
          }
        }
      }
    }
  }

  expect_failures = [aws_eks_node_group.autoscaled]
}

run "standalone_default_egress" {
  command = plan
  assert {
    condition = (
      aws_security_group_rule.cluster_egress[0].type == "egress" &&
      aws_security_group_rule.cluster_egress[0].protocol == "-1" &&
      aws_security_group_rule.cluster_egress[0].cidr_blocks == tolist(["0.0.0.0/0"]) &&
      aws_security_group_rule.node_egress[0].type == "egress" &&
      aws_security_group_rule.node_egress[0].cidr_blocks == tolist(["0.0.0.0/0"])
    )
    error_message = "Module-owned groups must retain default outbound access as separate rules."
  }
}

run "no_default_egress_for_external_groups" {
  command = plan
  variables {
    create_security_group      = false
    security_group_id          = "sg-external-cluster"
    create_node_security_group = false
    node_security_group_id     = "sg-external-node"
  }
  assert {
    condition     = length(aws_security_group_rule.cluster_egress) == 0 && length(aws_security_group_rule.node_egress) == 0
    error_message = "External groups must not receive default egress rules."
  }
}

run "disable_recommended_node_egress" {
  command = plan
  variables {
    node_security_group_enable_recommended_rules = false
  }
  assert {
    condition     = length(aws_security_group_rule.node_egress) == 0 && length(aws_security_group_rule.cluster_egress) == 1
    error_message = "Disabling recommended node rules must leave cluster egress intact."
  }
}
