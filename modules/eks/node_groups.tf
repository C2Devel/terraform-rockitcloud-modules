resource "aws_eks_node_group" "this" {
  for_each = { for key, group in local.node_groups : key => group if var.create && !local.cluster_autoscaler_enabled }

  cluster_name    = aws_eks_cluster.this[0].name
  node_group_name = each.value.name

  subnet_ids     = each.value.subnet_ids
  instance_types = each.value.instance_types
  capacity_type  = each.value.capacity_type
  disk_size      = each.value.disk_size
  labels         = each.value.labels

  scaling_config {
    min_size     = each.value.min_size
    max_size     = each.value.max_size
    desired_size = local.node_group_desired_sizes[each.key]
  }

  dynamic "taint" {
    for_each = each.value.taints

    content {
      key    = taint.value.key
      value  = taint.value.value
      effect = taint.value.effect
    }
  }

  dynamic "update_config" {
    for_each = each.value.update_config == null ? [] : [each.value.update_config]

    content {
      max_unavailable            = update_config.value.max_unavailable
      max_unavailable_percentage = update_config.value.max_unavailable_percentage
    }
  }

  dynamic "remote_access" {
    for_each = each.value.remote_access == null ? [] : [each.value.remote_access]

    content {
      ec2_ssh_key = remote_access.value.ec2_ssh_key
    }
  }

  tags = merge(
    local.common_tags,
    {
      Name = each.value.name
    },
    each.value.tags
  )

  lifecycle {
    replace_triggered_by = [
      aws_eks_cluster.this[0].arn,
      aws_eks_cluster.this[0].vpc_config[0].security_group_ids,
    ]

    precondition {
      condition     = length(local.node_group_errors[each.key]) == 0
      error_message = join(" ", local.node_group_errors[each.key])
    }
  }
}

resource "aws_eks_node_group" "autoscaled" {
  for_each = { for key, group in local.node_groups : key => group if var.create && local.cluster_autoscaler_enabled }

  cluster_name    = aws_eks_cluster.this[0].name
  node_group_name = each.value.name

  subnet_ids     = each.value.subnet_ids
  instance_types = each.value.instance_types
  capacity_type  = each.value.capacity_type
  disk_size      = each.value.disk_size
  labels         = each.value.labels

  scaling_config {
    min_size     = each.value.min_size
    max_size     = each.value.max_size
    desired_size = local.node_group_desired_sizes[each.key]
  }

  dynamic "taint" {
    for_each = each.value.taints

    content {
      key    = taint.value.key
      value  = taint.value.value
      effect = taint.value.effect
    }
  }

  dynamic "update_config" {
    for_each = each.value.update_config == null ? [] : [each.value.update_config]

    content {
      max_unavailable            = update_config.value.max_unavailable
      max_unavailable_percentage = update_config.value.max_unavailable_percentage
    }
  }

  dynamic "remote_access" {
    for_each = each.value.remote_access == null ? [] : [each.value.remote_access]

    content {
      ec2_ssh_key = remote_access.value.ec2_ssh_key
    }
  }

  tags = merge(
    local.common_tags,
    {
      Name = each.value.name
    },
    each.value.tags
  )

  lifecycle {
    ignore_changes = [scaling_config[0].desired_size]

    replace_triggered_by = [
      aws_eks_cluster.this[0].arn,
      aws_eks_cluster.this[0].vpc_config[0].security_group_ids,
    ]

    precondition {
      condition     = length(local.node_group_errors[each.key]) == 0
      error_message = join(" ", local.node_group_errors[each.key])
    }
  }
}
