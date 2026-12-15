resource "aws_paas_pgsql" "this" {
  name                         = var.name
  instance_type                = var.instance_type
  ssh_key_name                 = var.ssh_key_name
  subnet_ids                   = length(var.subnet_ids) > 0 ? var.subnet_ids : null
  network_interface_ids        = length(var.network_interface_ids) > 0 ? var.network_interface_ids : null
  security_group_ids           = var.security_group_ids
  high_availability            = local.high_availability
  arbitrator_required          = local.arbitrator_required
  instance_qty                 = local.instance_qty
  delete_interfaces_on_destroy = var.delete_interfaces_on_destroy
  user_data                    = var.user_data
  user_data_content_type       = var.user_data_content_type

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

  dynamic "backup_settings" {
    for_each = var.backup_settings[*]
    content {
      enabled            = backup_settings.value.enabled
      bucket_name        = backup_settings.value.bucket_name
      user_login         = backup_settings.value.user_login
      start_time         = backup_settings.value.start_time
      expiration_days    = backup_settings.value.expiration_days
      notification_email = backup_settings.value.notification_email
    }
  }

  pgsql {
    version                          = var.engine_version
    replication_mode                 = var.replication_mode
    options                          = var.options
    autovacuum                       = var.parameters.autovacuum
    autovacuum_max_workers           = var.parameters.autovacuum_max_workers
    autovacuum_analyze_scale_factor  = var.parameters.autovacuum_analyze_scale_factor
    autovacuum_vacuum_scale_factor   = var.parameters.autovacuum_vacuum_scale_factor
    autovacuum_vacuum_cost_delay     = var.parameters.autovacuum_vacuum_cost_delay
    autovacuum_vacuum_cost_limit     = var.parameters.autovacuum_vacuum_cost_limit
    max_connections                  = var.parameters.max_connections
    effective_io_concurrency         = var.parameters.effective_io_concurrency
    max_worker_processes             = var.parameters.max_worker_processes
    max_parallel_workers             = var.parameters.max_parallel_workers
    max_parallel_workers_per_gather  = var.parameters.max_parallel_workers_per_gather
    max_parallel_maintenance_workers = var.parameters.max_parallel_maintenance_workers
    shared_buffers                   = local.memory_in_bytes.shared_buffers
    effective_cache_size             = local.memory_in_bytes.effective_cache_size
    work_mem                         = local.memory_in_bytes.work_mem
    maintenance_work_mem             = local.memory_in_bytes.maintenance_work_mem
    wal_buffers                      = var.parameters.wal_buffers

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

  timeouts {
    create = var.timeouts.service.create
    update = var.timeouts.service.update
    delete = var.timeouts.service.delete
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
      error_message = "Single topology requires one subnet. High availability requires one or three subnets."
    }

    precondition {
      condition     = length(var.network_interface_ids) == 0 || length(var.network_interface_ids) == local.interface_count
      error_message = "Provide one network interface per node, including the arbitrator."
    }

    precondition {
      condition     = length(var.subnet_ids) != 3 || length(distinct(data.aws_subnet.selected[*].availability_zone)) == 3
      error_message = "Three subnets must use distinct availability zones."
    }

    precondition {
      condition = length(distinct(concat(
        data.aws_subnet.selected[*].vpc_id,
        data.aws_network_interface.selected[*].vpc_id,
        data.aws_security_group.selected[*].vpc_id,
      ))) <= 1
      error_message = "All subnets, network interfaces, and security groups must belong to the same VPC."
    }

    precondition {
      condition     = var.topology == "cluster" || var.node_count == null
      error_message = "Set node_count only for the cluster topology."
    }

    precondition {
      condition     = local.high_availability == (var.replication_mode != null)
      error_message = "Set replication_mode for arbitrator and cluster, and omit it for single."
    }

    precondition {
      condition = alltrue([
        for volume in [var.root_volume, var.data_volume] :
        try(trimspace(volume.type) != "" && volume.size > 0 && floor(volume.size) == volume.size, false) &&
        (volume.iops == null ? volume.type != "io2" : volume.type == "io2" && volume.iops > 0 && floor(volume.iops) == volume.iops)
      ])
      error_message = "Volumes require a type and a positive integer size in GiB. Supply positive integer IOPS for io2 only."
    }

    precondition {
      condition = var.auto_disk_expansion == null ? true : try(
        contains(range(70, 91), var.auto_disk_expansion.condition_value) &&
        var.auto_disk_expansion.max_size_gb >= 8 &&
        var.auto_disk_expansion.max_size_gb % 8 == 0 &&
        var.auto_disk_expansion.max_size_gb > var.data_volume.size,
        false,
      )
      error_message = "Use an integer threshold from 70 to 90 and a maximum in multiples of 8 GiB above data_volume.size, including when disabling expansion. After automatic growth, choose a maximum above the actual disk size in K2."
    }

    precondition {
      condition     = (var.user_data == null) == (var.user_data_content_type == null)
      error_message = "Set user_data and user_data_content_type together."
    }

    precondition {
      condition = length(setintersection(
        [for name in local.dedicated_pgsql_fields : lower(replace(name, "_", ""))],
        [for name in keys(var.options) : lower(replace(name, "_", ""))],
      )) == 0
      error_message = "options cannot contain typed or dedicated fields such as maxConnections, vendor, TLS, or PgBouncer settings."
    }
  }
}
