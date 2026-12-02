resource "aws_eks_cluster" "this" {
  count = var.create ? 1 : 0

  name    = local.cluster_name
  version = local.kubernetes_version

  kubernetes_network_config {
    ip_family         = local.ip_family
    service_ipv4_cidr = local.service_ipv4_cidr
    pod_ipv4_cidr     = var.pod_ipv4_cidr
  }

  dynamic "legacy_cluster_params" {
    for_each = local.legacy_cluster_params == null ? [] : [local.legacy_cluster_params]

    content {
      dynamic "cluster_autoscaler_config" {
        for_each = legacy_cluster_params.value.cluster_autoscaler_config == null ? [] : [legacy_cluster_params.value.cluster_autoscaler_config]

        content {
          cluster_autoscaler_required = cluster_autoscaler_config.value.cluster_autoscaler_required
          cluster_autoscaler_user     = cluster_autoscaler_config.value.cluster_autoscaler_user
        }
      }

      dynamic "docker_registry_config" {
        for_each = legacy_cluster_params.value.docker_registry_config == null ? [] : [legacy_cluster_params.value.docker_registry_config]

        content {
          volume_size = docker_registry_config.value.volume_size
          volume_type = docker_registry_config.value.volume_type
          volume_iops = docker_registry_config.value.volume_iops
        }
      }

      dynamic "ebs_provider_config" {
        for_each = legacy_cluster_params.value.ebs_provider_config == null ? [] : [legacy_cluster_params.value.ebs_provider_config]

        content {
          ebs_user = ebs_provider_config.value.ebs_user
        }
      }

      dynamic "ingress_config" {
        for_each = legacy_cluster_params.value.ingress_config == null ? [] : [legacy_cluster_params.value.ingress_config]

        content {
          instance_type = ingress_config.value.instance_type
          volume_size   = ingress_config.value.volume_size
          volume_type   = ingress_config.value.volume_type
          public_ip     = ingress_config.value.public_ip
          volume_iops   = ingress_config.value.volume_iops
        }
      }

      dynamic "master_config" {
        for_each = legacy_cluster_params.value.master_config == null ? [] : [legacy_cluster_params.value.master_config]

        content {
          high_availability = master_config.value.high_availability
          instance_type     = master_config.value.instance_type
          volume_size       = master_config.value.volume_size
          volume_type       = master_config.value.volume_type
          public_ip         = master_config.value.public_ip
          volume_iops       = master_config.value.volume_iops
        }
      }

      dynamic "nlb_provider_config" {
        for_each = legacy_cluster_params.value.nlb_provider_config == null ? [] : [legacy_cluster_params.value.nlb_provider_config]

        content {
          nlb_user = nlb_provider_config.value.nlb_user
        }
      }

      dynamic "placement_config" {
        for_each = legacy_cluster_params.value.placement_config == null ? [] : [legacy_cluster_params.value.placement_config]

        content {
          affinity = placement_config.value.affinity
          host_id  = placement_config.value.host_id
          tenancy  = placement_config.value.tenancy
        }
      }

      dynamic "user_data_config" {
        for_each = legacy_cluster_params.value.user_data_config == null ? [] : [legacy_cluster_params.value.user_data_config]

        content {
          user_data              = user_data_config.value.user_data
          user_data_content_type = user_data_config.value.user_data_content_type
        }
      }
    }
  }

  dynamic "remote_access_config" {
    for_each = var.cluster_remote_access == null ? [] : [var.cluster_remote_access]

    content {
      ec2_ssh_key = remote_access_config.value.ec2_ssh_key
    }
  }

  role_arn = var.role_arn

  vpc_config {
    subnet_ids         = local.control_plane_subnet_ids
    security_group_ids = local.cluster_security_group_ids
  }

  tags = merge(local.common_tags, var.cluster_tags)

  dynamic "timeouts" {
    for_each = local.timeouts == null ? [] : [local.timeouts]

    content {
      create = timeouts.value.create
      update = timeouts.value.update
      delete = timeouts.value.delete
    }
  }

  lifecycle {
    ignore_changes = [
      legacy_cluster_params[0].ebs_provider_config[0].ebs_user,
      legacy_cluster_params[0].nlb_provider_config[0].nlb_user,
      legacy_cluster_params[0].cluster_autoscaler_config[0].cluster_autoscaler_user,
    ]

    precondition {
      condition     = local.cluster_name != "" && can(regex("^[A-Za-z0-9][A-Za-z0-9_-]{0,99}$", local.cluster_name))
      error_message = "Set name (preferred) or cluster_name to a valid 1-100 character cluster name."
    }

    precondition {
      condition     = local.kubernetes_version != ""
      error_message = "Set kubernetes_version (preferred) or cluster_version."
    }

    precondition {
      condition     = length(local.control_plane_subnet_ids) > 0
      error_message = "At least one subnet ID is required."
    }

    precondition {
      condition     = local.high_availability || length(local.control_plane_subnet_ids) == 1
      error_message = "Non-HA clusters (master_config.high_availability = false) require exactly one control-plane subnet, got ${length(local.control_plane_subnet_ids)}. To keep several subnet_ids for node groups, set control_plane_subnet_ids to a single subnet for the master. Use high_availability = true for multi-AZ / multi-subnet control planes."
    }

    precondition {
      condition     = !local.high_availability || try(local.legacy_cluster_params.docker_registry_config, null) == null
      error_message = "Docker registry (legacy_cluster_params.docker_registry_config) is not supported on high-availability clusters: K2 rejects it with UnsupportedHighAvailabilityService. Set master_config.high_availability = false or omit docker_registry_config."
    }

    precondition {
      condition     = !(local.create_security_group || var.create_node_security_group) || (var.vpc_id != null && var.vpc_id != "")
      error_message = "vpc_id is required when creating either the cluster or the node security group."
    }

    precondition {
      condition     = local.create_security_group || local.provided_cluster_security_group_id != ""
      error_message = "security_group_id is required when create_security_group is false."
    }

    precondition {
      condition = (
        local.create_security_group || var.create_node_security_group ||
        var.node_security_group_id == "" ||
        local.provided_cluster_security_group_id != var.node_security_group_id
      )
      error_message = "Use different existing security groups for the cluster and nodes. Reusing the same ID would create duplicate connectivity rules."
    }

    precondition {
      condition     = local.additional_rule_keys_unique
      error_message = "Additional security group rule keys must not collide with generated <rule>:<cidr> keys. Rename the conflicting rule."
    }

    precondition {
      condition     = length(local.cluster_api_access_cidrs) > 0
      error_message = "Set cluster_api_access_cidrs to at least one CIDR. An empty list leaves the Kubernetes API unreachable."
    }

    precondition {
      condition     = length(local.compatibility_alias_conflicts) == 0
      error_message = "Conflicting v20/v21 compatibility inputs: ${join(", ", local.compatibility_alias_conflicts)}."
    }
  }
}

data "aws_eks_cluster_kubeconfig" "this" {
  count = var.create ? 1 : 0

  name = aws_eks_cluster.this[0].name
}
