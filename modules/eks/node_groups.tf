resource "aws_eks_node_group" "this" {
  for_each = { for key, group in local.node_groups : key => group if var.create }

  cluster_name    = aws_eks_cluster.this[0].name
  node_group_name = try(each.value.name, null) != null ? each.value.name : each.key

  subnet_ids     = try(each.value.subnet_ids, null) != null ? each.value.subnet_ids : var.subnet_ids
  instance_types = try(each.value.instance_types, ["c5.large"])
  capacity_type  = try(each.value.capacity_type, "ON_DEMAND")
  disk_size      = try(each.value.disk_size, 20)
  labels         = try(each.value.labels, {})

  scaling_config {
    min_size     = try(each.value.min_size, 1)
    max_size     = try(each.value.max_size, 3)
    desired_size = try(each.value.desired_size, 1)
  }

  dynamic "taint" {
    for_each = try(each.value.taints, {})

    content {
      key    = taint.value.key
      value  = taint.value.value
      effect = taint.value.effect
    }
  }

  dynamic "update_config" {
    for_each = try(each.value.update_config, null) == null ? [] : [each.value.update_config]

    content {
      max_unavailable            = update_config.value.max_unavailable
      max_unavailable_percentage = update_config.value.max_unavailable_percentage
    }
  }

  dynamic "remote_access" {
    for_each = try(each.value.remote_access, null) == null ? [] : [each.value.remote_access]

    content {
      ec2_ssh_key               = remote_access.value.ec2_ssh_key
      source_security_group_ids = try(remote_access.value.source_security_group_ids, null)
    }
  }

  tags = merge(
    local.common_tags,
    {
      Name = try(each.value.name, null) != null ? each.value.name : each.key
    },
    try(each.value.tags, {})
  )

  lifecycle {
    precondition {
      condition     = length(try(each.value.subnet_ids, var.subnet_ids)) > 0
      error_message = "Managed node group ${each.key} requires at least one subnet ID."
    }

    precondition {
      condition     = length(try(each.value.instance_types, ["c5.large"])) > 0
      error_message = "Managed node group ${each.key} requires at least one instance type."
    }

    precondition {
      condition     = try(each.value.capacity_type, "ON_DEMAND") == "ON_DEMAND"
      error_message = "Managed node group ${each.key} supports only ON_DEMAND capacity."
    }

    precondition {
      condition = (
        try(each.value.min_size, 1) >= 1 &&
        try(each.value.max_size, 3) >= 1 &&
        try(each.value.desired_size, 1) >= try(each.value.min_size, 1) &&
        try(each.value.desired_size, 1) <= try(each.value.max_size, 3)
      )
      error_message = "Managed node group ${each.key} must satisfy 1 <= min_size <= desired_size <= max_size."
    }

    precondition {
      condition = !(
        try(each.value.kubernetes_version, null) != null &&
        try(each.value.cluster_version, null) != null &&
        try(each.value.kubernetes_version, null) != try(each.value.cluster_version, null)
      )
      error_message = "Managed node group ${each.key} has conflicting kubernetes_version and cluster_version aliases."
    }

    precondition {
      condition = alltrue([
        for key, value in try(each.value.labels, {}) :
        length(split("/", key)) <= 2 &&
        length(element(reverse(split("/", key)), 0)) >= 1 &&
        length(element(reverse(split("/", key)), 0)) <= 63 &&
        length(value) >= 1 && length(value) <= 63
      ])
      error_message = "Managed node group ${each.key} label names and values must each contain 1-63 characters; keys may include one Kubernetes DNS prefix."
    }

    precondition {
      condition = (
        try(each.value.ami_id, null) == null &&
        try(each.value.ami_type, null) == null &&
        try(each.value.force_update_version, null) == null &&
        try(each.value.node_role_arn, null) == null &&
        try(each.value.release_version, null) == null &&
        try(each.value.create_launch_template, null) == null &&
        try(each.value.launch_template_id, null) == null &&
        try(each.value.launch_template_name, null) == null
      )
      error_message = "Managed node group ${each.key} cannot use IAM roles, custom AMIs, release versions, force updates, or launch templates."
    }

    precondition {
      condition = (
        try(each.value.update_config, null) == null ||
        (
          (try(each.value.update_config.max_unavailable, null) == null) !=
          (try(each.value.update_config.max_unavailable_percentage, null) == null)
        )
      )
      error_message = "Managed node group ${each.key} update_config must set exactly one unavailable limit."
    }
  }
}
