resource "aws_paas_service" "this" {
  name                         = var.name
  instance_type                = var.instance_type
  ssh_key_name                 = var.ssh_key_name
  subnet_ids                   = local.subnet_count > 0 ? var.subnet_ids : null
  network_interface_ids        = local.use_interfaces ? var.network_interface_ids : null
  security_group_ids           = var.security_group_ids
  high_availability            = local.high_availability
  arbitrator_required          = local.arbitrator_required
  instance_qty                 = local.instance_qty
  delete_interfaces_on_destroy = coalesce(var.delete_interfaces_on_destroy, !local.use_interfaces)

  root_volume {
    type = var.root_volume.type
    size = var.root_volume.size
    iops = var.root_volume.iops
  }

  data_volume {
    type = var.data_volume.type
    size = var.data_volume.size
    iops = var.data_volume.iops
  }

  dynamic "auto_disk_expansion" {
    for_each = var.auto_disk_expansion[*]
    content {
      enabled         = true
      condition_value = auto_disk_expansion.value.condition_value
      max_size_gb     = auto_disk_expansion.value.max_size_gb
    }
  }

  elk {
    class           = "logging"
    version         = var.engine_version
    password        = var.password
    allow_anonymous = tostring(local.allow_anonymous)
    anonymous_role  = local.anonymous_role
    options         = var.options

    dynamic "monitoring" {
      for_each = var.monitoring[*]
      content {
        monitor_by        = monitoring.value.monitor_by
        monitoring_labels = monitoring.value.monitoring_labels
      }
    }
  }

  lifecycle {
    precondition {
      condition     = (local.subnet_count > 0) != local.use_interfaces
      error_message = "Specify exactly one of subnet_ids and network_interface_ids."
    }

    precondition {
      condition     = local.is_cluster || var.node_count == null
      error_message = "Specify node_count only for the cluster topology."
    }

    precondition {
      condition = local.subnet_count == 0 || (
        local.high_availability ? contains([1, 3], local.subnet_count) : local.subnet_count == 1
      )
      error_message = "standalone requires one subnet. High availability requires one or three subnets."
    }

    precondition {
      condition     = local.subnet_count != 3 || length(distinct(data.aws_subnet.selected[*].availability_zone)) == 3
      error_message = "Three subnets must use distinct availability zones."
    }

    precondition {
      condition = !local.use_interfaces || (
        local.is_cluster ? contains(range(3, 10), local.interface_count) : local.interface_count == local.vm_count
      )
      error_message = "Provide one ENI for standalone, three for arbitrator, or 3 to 9 for cluster."
    }

    precondition {
      condition     = !local.use_interfaces || var.node_count == null || var.node_count == local.interface_count
      error_message = "node_count must match the number of network_interface_ids."
    }

    precondition {
      condition = length(local.interfaces_per_zone) <= 1 ? true : (
        length(local.interfaces_per_zone) == 3 &&
        max(local.interfaces_per_zone...) - min(local.interfaces_per_zone...) <= 1
      )
      error_message = "Place all network interfaces in one availability zone, or use three zones with interface counts differing by at most one."
    }

    precondition {
      condition     = length(local.selected_vpc_ids) == 1
      error_message = "All subnets, network interfaces, and security groups must belong to the same VPC."
    }

    precondition {
      condition     = var.auto_disk_expansion == null ? true : var.auto_disk_expansion.max_size_gb > var.data_volume.size
      error_message = "auto_disk_expansion.max_size_gb must exceed data_volume.size."
    }

    precondition {
      condition     = local.password_configured || (var.allow_anonymous == null && var.anonymous_role == null)
      error_message = "Set allow_anonymous or anonymous_role only when password is set."
    }

    precondition {
      condition     = var.anonymous_role == null || var.allow_anonymous == true
      error_message = "Set anonymous_role only with allow_anonymous = true."
    }

    precondition {
      condition     = length(local.conflicting_options) == 0
      error_message = "Remove reserved service parameters from options: ${join(", ", local.conflicting_options)}."
    }

    postcondition {
      condition = !local.use_interfaces || (
        toset(self.instances[*].interface_id) == toset(var.network_interface_ids)
      )
      error_message = "The interfaces reported on the ELK nodes differ from network_interface_ids. RockitCloud 26.3.0 supports selecting interfaces at creation."
    }
  }
}
