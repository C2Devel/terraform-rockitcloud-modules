resource "aws_paas_service" "this" {
  name                         = var.name
  instance_type                = var.instance_type
  ssh_key_name                 = var.ssh_key_name
  subnet_ids                   = local.subnet_count > 0 ? var.subnet_ids : null
  network_interface_ids        = local.use_existing_enis ? var.network_interface_ids : null
  security_group_ids           = var.security_group_ids
  high_availability            = local.high_availability
  instance_qty                 = local.high_availability ? local.node_count : null
  delete_interfaces_on_destroy = coalesce(var.delete_interfaces_on_destroy, !local.use_existing_enis)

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
    for_each = var.auto_disk_expansion ? [local.expansion] : []
    content {
      enabled         = true
      condition_value = auto_disk_expansion.value.condition_value
      max_size_gb     = auto_disk_expansion.value.max_size_gb
    }
  }

  rabbitmq {
    class    = "message_broker"
    version  = var.engine_version
    password = var.password
    options  = var.options

    dynamic "monitoring" {
      for_each = local.monitoring_enabled ? [var.monitoring_settings] : []
      content {
        monitor_by        = monitoring.value.monitor_by
        monitoring_labels = monitoring.value.monitoring_labels
      }
    }

    dynamic "logging" {
      for_each = local.logging_enabled ? [var.logging_settings] : []
      content {
        log_to       = logging.value.log_to
        logging_tags = logging.value.logging_tags
      }
    }
  }

  lifecycle {
    precondition {
      condition     = !local.monitoring_enabled || var.monitoring_settings.monitor_by != null
      error_message = "Set monitoring_settings.monitor_by when monitoring is enabled."
    }

    precondition {
      condition     = !local.logging_enabled || var.logging_settings.log_to != null
      error_message = "Set logging_settings.log_to when logging is enabled."
    }

    precondition {
      condition     = (local.subnet_count > 0) != local.use_existing_enis
      error_message = "Specify exactly one of subnet_ids and network_interface_ids."
    }

    precondition {
      condition     = contains([1, 3, 4, 5, 6, 7, 8, 9], local.node_count)
      error_message = "RabbitMQ requires 1 or 3 to 9 nodes. Set node_count or supply that number of network interfaces."
    }

    precondition {
      condition     = local.subnet_count <= 1 || (local.high_availability && local.subnet_count == 3)
      error_message = "A single RabbitMQ node requires one subnet. High availability requires one or three subnets."
    }

    precondition {
      condition     = local.subnet_count != 3 || length(distinct(data.aws_subnet.selected[*].availability_zone)) == 3
      error_message = "Three subnets must use distinct availability zones."
    }

    precondition {
      condition     = !local.use_existing_enis || local.interface_count == local.node_count
      error_message = "node_count must match the number of network_interface_ids when using pre-created interfaces."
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
      condition     = !var.auto_disk_expansion || local.expansion.max_size_gb > var.data_volume.size
      error_message = "auto_disk_expansion_settings.max_size_gb must exceed data_volume.size."
    }

    # The provider accepts ENI IDs at creation but has no handler for reattaching nodes.
    postcondition {
      condition     = !local.use_existing_enis || toset(self.instances[*].interface_id) == toset(var.network_interface_ids)
      error_message = "The attached RabbitMQ interfaces differ from network_interface_ids. RockitCloud 26.2.7 supports ENI selection only at creation. Restore the attached IDs or plan a separate migration."
    }
  }
}
