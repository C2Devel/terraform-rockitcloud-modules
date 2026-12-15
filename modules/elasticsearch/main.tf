resource "aws_paas_service" "this" {
  name                         = var.name
  instance_type                = var.instance_type
  ssh_key_name                 = var.ssh_key_name
  subnet_ids                   = length(var.subnet_ids) > 0 ? var.subnet_ids : null
  network_interface_ids        = local.interface_count > 0 ? var.network_interface_ids : null
  security_group_ids           = var.security_group_ids
  high_availability            = local.high_availability
  arbitrator_required          = local.arbitrator_required
  instance_qty                 = local.instance_qty
  delete_interfaces_on_destroy = coalesce(var.delete_interfaces_on_destroy, local.interface_count == 0)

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

  elasticsearch {
    class           = "search"
    version         = var.engine_version
    password        = var.password
    kibana          = local.kibana_enabled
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

    dynamic "logging" {
      for_each = var.logging[*]
      content {
        log_to       = logging.value.log_to
        logging_tags = logging.value.logging_tags
      }
    }
  }

  lifecycle {
    precondition {
      condition     = (length(var.subnet_ids) > 0) != (local.interface_count > 0)
      error_message = "Specify exactly one of subnet_ids and network_interface_ids."
    }

    precondition {
      condition     = var.topology == "cluster" || var.node_count == null
      error_message = "Specify node_count only for the cluster topology."
    }

    precondition {
      condition     = var.topology == "cluster" ? contains(range(3, 10), local.instance_qty) : true
      error_message = "cluster requires 3 to 9 nodes, including when the count comes from network_interface_ids."
    }

    precondition {
      condition = length(var.subnet_ids) == 0 || (
        local.high_availability ? contains([1, 3], length(var.subnet_ids)) : length(var.subnet_ids) == 1
      )
      error_message = "standalone requires one subnet. High availability requires one or three subnets."
    }

    precondition {
      condition     = length(var.subnet_ids) != 3 || length(distinct(data.aws_subnet.selected[*].availability_zone)) == 3
      error_message = "Three subnets must use distinct availability zones."
    }

    precondition {
      condition     = local.interface_count == 0 || local.interface_count == local.vm_count
      error_message = "Provide one network interface per VM, including the arbitrator when applicable. When node_count is set, it must match the number of interfaces."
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
      condition = var.auto_disk_expansion == null ? true : (
        var.data_volume.type != "nv1" && var.auto_disk_expansion.max_size_gb > var.data_volume.size
      )
      error_message = "auto_disk_expansion.max_size_gb must exceed data_volume.size. Automatic expansion is unavailable for nv1."
    }

    precondition {
      condition = var.kibana == null ? true : (
        local.password_configured || (var.kibana.allow_anonymous == null && var.kibana.anonymous_role == null)
      )
      error_message = "Set kibana.allow_anonymous or kibana.anonymous_role only when password is set."
    }

    # The provider accepts ENI IDs at creation but has no handler for reattaching nodes.
    postcondition {
      condition = local.interface_count == 0 ? true : (
        toset(self.instances[*].interface_id) == toset(var.network_interface_ids)
      )
      error_message = "The interfaces reported on the Elasticsearch nodes differ from network_interface_ids. RockitCloud 26.2.7 supports selecting interfaces at creation."
    }
  }
}
