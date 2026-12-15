resource "aws_paas_service" "this" {
  name                         = var.name
  instance_type                = var.instance_type
  ssh_key_name                 = var.ssh_key_name
  subnet_ids                   = length(var.subnet_ids) > 0 ? var.subnet_ids : null
  network_interface_ids        = local.interface_count > 0 ? var.network_interface_ids : null
  security_group_ids           = var.security_group_ids
  high_availability            = local.high_availability
  instance_qty                 = local.high_availability ? local.instance_count : null
  additional_roles             = local.dedicated ? null : ["coordinator"]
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

  dynamic "coordinator" {
    for_each = var.coordinator == null ? [] : [var.coordinator]
    content {
      instance_type    = coordinator.value.instance_type
      root_volume_type = coordinator.value.root_volume.type
      root_volume_size = coordinator.value.root_volume.size
      root_volume_iops = coordinator.value.root_volume.iops
      data_volume_type = try(coordinator.value.data_volume.type, null)
      data_volume_size = try(coordinator.value.data_volume.size, null)
      data_volume_iops = try(coordinator.value.data_volume.iops, null)
    }
  }

  dynamic "auto_disk_expansion" {
    for_each = var.auto_disk_expansion ? [var.auto_disk_expansion_settings] : []
    content {
      enabled         = true
      condition_value = auto_disk_expansion.value.condition_value
      max_size_gb     = local.expansion_max_size_gb
    }
  }

  kafka {
    class   = "message_broker"
    version = var.engine_version
    options = var.options

    dynamic "monitoring" {
      for_each = var.monitoring == "enabled" ? [var.monitoring_settings] : []
      content {
        monitor_by        = monitoring.value.monitor_by
        monitoring_labels = monitoring.value.monitoring_labels
      }
    }

    dynamic "logging" {
      for_each = var.logging == "enabled" ? [var.logging_settings] : []
      content {
        log_to       = logging.value.log_to
        logging_tags = logging.value.logging_tags
      }
    }
  }

  lifecycle {
    precondition {
      condition     = local.dedicated == (var.coordinator != null)
      error_message = "Supply coordinator for the dedicated topology and omit it for the combined topology."
    }

    precondition {
      condition = contains(range(3, 10), local.broker_count) || (
        !local.dedicated && local.broker_count == 1
      )
      error_message = "Set broker_count or supply enough network interfaces for 1 or 3 to 9 combined brokers, or 3 to 9 brokers plus three dedicated coordinators."
    }

    precondition {
      condition     = (length(var.subnet_ids) > 0) != (local.interface_count > 0)
      error_message = "Specify exactly one of subnet_ids and network_interface_ids."
    }

    precondition {
      condition = length(var.subnet_ids) == 0 || (
        local.high_availability ? contains([1, 3], length(var.subnet_ids)) : length(var.subnet_ids) == 1
      )
      error_message = "A single Kafka node requires one subnet. High availability requires one or three subnets."
    }

    precondition {
      condition     = length(var.subnet_ids) != 3 || length(distinct(data.aws_subnet.selected[*].availability_zone)) == 3
      error_message = "Three subnets must use distinct availability zones."
    }

    precondition {
      condition     = local.interface_count == 0 || local.interface_count == local.instance_count
      error_message = "Supply one network_interface_ids entry per VM, accounting for three extra VMs in the dedicated topology."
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
      condition     = length(local.invalid_data_volumes) == 0
      error_message = "Invalid data volume for: ${join(", ", local.invalid_data_volumes)}. Use gp2 or io2 with at least 8 GiB in steps of 8 GiB."
    }

    precondition {
      condition     = length(local.invalid_root_volumes) == 0
      error_message = "Invalid root volume for: ${join(", ", local.invalid_root_volumes)}. Use gp2 or io2 and a positive integer size in GiB."
    }

    precondition {
      condition     = length(local.invalid_iops_volumes) == 0
      error_message = "Invalid IOPS for ${join(", ", local.invalid_iops_volumes)}. For io2, set an integer from 100 to 50000, up to 50 IOPS per GiB of configured volume size. For gp2, omit iops."
    }

    precondition {
      condition     = !var.auto_disk_expansion || try(local.expansion_max_size_gb > var.data_volume.size, false)
      error_message = "auto_disk_expansion_settings.max_size_gb must exceed data_volume.size."
    }

    precondition {
      condition = var.monitoring == "enabled" ? var.monitoring_settings.monitor_by != null : (
        var.monitoring_settings.monitor_by == null && length(var.monitoring_settings.monitoring_labels) == 0
      )
      error_message = "Set monitoring_settings.monitor_by when monitoring is enabled. Omit monitor_by and monitoring_labels when monitoring is disabled."
    }

    precondition {
      condition = var.logging == "enabled" ? var.logging_settings.log_to != null : (
        var.logging_settings.log_to == null && length(var.logging_settings.logging_tags) == 0
      )
      error_message = "Set logging_settings.log_to when logging is enabled. Omit log_to and logging_tags when logging is disabled."
    }

    # The provider accepts ENI IDs at creation but has no handler for reattaching nodes.
    postcondition {
      condition = local.interface_count == 0 ? true : (
        toset(self.instances[*].interface_id) == toset(var.network_interface_ids)
      )
      error_message = "The interfaces reported on the Kafka nodes differ from network_interface_ids. RockitCloud 26.2.7 supports selecting interfaces at creation."
    }
  }
}
