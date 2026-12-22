resource "aws_paas_service" "this" {
  name                         = var.name
  instance_type                = var.instance_type
  ssh_key_name                 = var.ssh_key_name
  subnet_ids                   = length(var.subnet_ids) == 0 ? null : var.subnet_ids
  network_interface_ids        = length(var.network_interface_ids) == 0 ? null : var.network_interface_ids
  security_group_ids           = var.security_group_ids
  high_availability            = local.high_availability
  instance_qty                 = local.topology.instance_qty
  delete_interfaces_on_destroy = coalesce(var.delete_interfaces_on_destroy, length(var.network_interface_ids) == 0)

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
      enabled         = auto_disk_expansion.value.enabled
      condition_value = auto_disk_expansion.value.condition_value
      max_size_gb     = auto_disk_expansion.value.max_size_gb
    }
  }

  redis {
    class            = var.service_class
    version          = var.engine_version
    cluster_type     = local.topology.cluster_type
    databases        = local.high_availability ? null : coalesce(var.parameters.databases, 16)
    maxmemory_policy = var.parameters.maxmemory_policy
    timeout          = var.parameters.timeout
    tcp_backlog      = var.parameters.tcp_backlog
    tcp_keepalive    = var.parameters.tcp_keepalive
    password         = var.password
    persistence_rdb  = var.persistence_rdb
    persistence_aof  = var.persistence_aof
    options          = var.options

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
      condition     = (length(var.subnet_ids) > 0) != (length(var.network_interface_ids) > 0)
      error_message = "Specify exactly one of subnet_ids and network_interface_ids."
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
      condition     = length(var.network_interface_ids) == 0 || length(var.network_interface_ids) == local.interface_count
      error_message = "Provide one network interface per Redis node."
    }

    precondition {
      condition = length(local.interfaces_by_zone) <= 1 || (
        length(local.interfaces_by_zone) == 3 && alltrue([
          for interfaces in values(local.interfaces_by_zone) : length(interfaces) == local.interface_count / 3
        ])
      )
      error_message = "Place all network interfaces in one availability zone or distribute them evenly across three availability zones."
    }

    precondition {
      condition     = length(local.selected_vpc_ids) <= 1
      error_message = "All subnets, network interfaces, and security groups must belong to the same VPC."
    }

    precondition {
      condition = alltrue([
        for volume in [var.root_volume, var.data_volume] : try(
          trimspace(volume.type) != "" && volume.size > 0 && floor(volume.size) == volume.size &&
          (volume.iops == null ? volume.type != "io2" : volume.type == "io2" && volume.iops > 0 && floor(volume.iops) == volume.iops),
          false,
        )
      ])
      error_message = "Volumes require a type and positive integer size in GiB. Set positive integer IOPS for io2 only."
    }

    precondition {
      condition = var.auto_disk_expansion == null ? true : try(
        var.auto_disk_expansion.max_size_gb > var.data_volume.size &&
        (!var.auto_disk_expansion.enabled || var.data_volume.type != "nv1"),
        false,
      )
      error_message = "Automatic expansion requires a maximum above data_volume.size. Enabled expansion is unavailable for nv1."
    }

    precondition {
      condition     = !local.high_availability || var.parameters.databases == null
      error_message = "Set parameters.databases only for the standalone topology."
    }

    precondition {
      condition     = length(local.conflicting_options) == 0
      error_message = "options cannot override Redis settings managed by dedicated module inputs, including the password, topology, persistence, and memory settings."
    }

    # RockitCloud 26.2.6 can plan an ENI edit without reattaching the nodes.
    postcondition {
      condition = length(var.network_interface_ids) == 0 ? true : (
        toset(self.instances[*].interface_id) == toset(var.network_interface_ids)
      )
      error_message = "The interfaces reported on the Redis nodes differ from network_interface_ids. Check the node attachments in K2. RockitCloud 26.2.6 supports selecting interfaces at creation only."
    }
  }
}
