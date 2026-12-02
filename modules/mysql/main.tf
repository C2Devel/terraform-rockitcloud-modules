resource "aws_paas_service" "this" {
  name                         = var.name
  instance_type                = var.instance_type
  ssh_key_name                 = var.ssh_key_name
  security_group_ids           = var.security_group_ids
  delete_interfaces_on_destroy = var.delete_interfaces_on_destroy
  user_data                    = var.user_data
  user_data_content_type       = var.user_data_content_type
  subnet_ids                   = length(var.subnet_ids) == 0 ? null : var.subnet_ids
  network_interface_ids        = length(var.network_interface_ids) == 0 ? null : var.network_interface_ids
  high_availability            = var.topology != "standalone"
  arbitrator_required          = var.topology == "arbitrator"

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

  timeouts {
    create = try(var.timeouts.create, null)
    update = try(var.timeouts.update, null)
    delete = try(var.timeouts.delete, null)
  }

  mysql {
    vendor                         = var.vendor
    version                        = var.engine_version
    options                        = var.options
    galera_options                 = var.galera_options
    bin_log_enabled                = local.provider_mysql_parameters.bin_log_enabled
    binlog_retention_days          = local.provider_mysql_parameters.binlog_retention_days
    connect_timeout                = local.provider_mysql_parameters.connect_timeout
    gcache_size                    = local.provider_mysql_parameters.gcache_size
    gcs_fc_factor                  = local.provider_mysql_parameters.gcs_fc_factor
    gcs_fc_limit                   = local.provider_mysql_parameters.gcs_fc_limit
    gcs_fc_master_slave            = local.provider_mysql_parameters.gcs_fc_master_slave
    gcs_fc_single_primary          = local.provider_mysql_parameters.gcs_fc_single_primary
    innodb_buffer_pool_instances   = local.provider_mysql_parameters.innodb_buffer_pool_instances
    innodb_buffer_pool_size        = local.provider_mysql_parameters.innodb_buffer_pool_size
    innodb_change_buffering        = local.provider_mysql_parameters.innodb_change_buffering
    innodb_flush_log_at_trx_commit = local.provider_mysql_parameters.innodb_flush_log_at_trx_commit
    innodb_io_capacity             = local.provider_mysql_parameters.innodb_io_capacity
    innodb_io_capacity_max         = local.provider_mysql_parameters.innodb_io_capacity_max
    innodb_log_file_size           = local.provider_mysql_parameters.innodb_log_file_size
    innodb_log_files_in_group      = local.provider_mysql_parameters.innodb_log_files_in_group
    innodb_purge_threads           = local.provider_mysql_parameters.innodb_purge_threads
    innodb_thread_concurrency      = local.provider_mysql_parameters.innodb_thread_concurrency
    innodb_strict_mode             = local.provider_mysql_parameters.innodb_strict_mode
    innodb_sync_array_size         = local.provider_mysql_parameters.innodb_sync_array_size
    max_allowed_packet             = local.provider_mysql_parameters.max_allowed_packet
    max_connect_errors             = local.provider_mysql_parameters.max_connect_errors
    max_connections                = local.provider_mysql_parameters.max_connections
    max_heap_table_size            = local.provider_mysql_parameters.max_heap_table_size
    pxc_strict_mode                = local.provider_mysql_parameters.pxc_strict_mode
    table_open_cache               = local.provider_mysql_parameters.table_open_cache
    thread_cache_size              = local.provider_mysql_parameters.thread_cache_size
    tmp_table_size                 = local.provider_mysql_parameters.tmp_table_size
    transaction_isolation          = local.provider_mysql_parameters.transaction_isolation
    wait_timeout                   = local.provider_mysql_parameters.wait_timeout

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

    dynamic "user" {
      for_each = local.ordered_user_keys
      content {
        name              = var.users[user.value].name
        host              = var.users[user.value].host
        global_privileges = var.users[user.value].global_privileges
        password          = lookup(var.user_passwords, user.value, null)
      }
    }

    dynamic "database" {
      for_each = local.ordered_databases
      content {
        name           = database.value.name
        charset        = database.value.charset
        collate        = database.value.collate
        backup_enabled = database.value.backup_enabled
        backup_id      = database.value.backup_id
        backup_db_name = database.value.backup_db_name

        dynamic "user" {
          for_each = database.value.ordered_grant_keys
          content {
            name       = try(var.users[user.value].name, null)
            privileges = database.value.users[user.value].privileges
            options    = database.value.users[user.value].options
          }
        }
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
        var.topology == "standalone" ? length(var.subnet_ids) == 1 : contains([1, 3], length(var.subnet_ids))
      )
      error_message = "Standalone requires one subnet. High availability requires one or three subnets."
    }
    precondition {
      condition     = length(var.network_interface_ids) == 0 || length(var.network_interface_ids) == (var.topology == "standalone" ? 1 : 3)
      error_message = "Supply one interface per service node."
    }
    precondition {
      condition     = length(var.subnet_ids) != 3 || length(distinct(data.aws_subnet.selected[*].availability_zone)) == 3
      error_message = "Three subnets must belong to distinct availability zones."
    }
    precondition {
      condition = alltrue([
        for id in concat(data.aws_subnet.selected[*].vpc_id, data.aws_network_interface.selected[*].vpc_id, data.aws_security_group.selected[*].vpc_id) : id == var.vpc_id
      ])
      error_message = "All subnets, interfaces, and security groups must belong to vpc_id."
    }
    precondition {
      condition     = var.tls == null && var.load_balancers == null && var.display_name == null && length(var.tags) == 0
      error_message = "The module does not support tls, load_balancers, display_name, or tags with the current provider schema."
    }
    precondition {
      condition     = local.user_keys == local.password_keys
      error_message = "user_passwords must contain exactly one password for each key in users."
    }
    precondition {
      condition     = alltrue(flatten([for db in values(var.databases) : [for key in keys(db.users) : contains(local.user_keys, key)]]))
      error_message = "Each database grant must reference a key in users."
    }
    precondition {
      condition     = var.mysql_parameters.binlog_retention_days == null || var.mysql_parameters.bin_log_enabled == true
      error_message = "binlog_retention_days requires bin_log_enabled = true."
    }
    precondition {
      condition     = var.topology != "standalone" || (length(var.galera_options) == 0 && alltrue([for key in local.galera_parameters : var.mysql_parameters[key] == null]))
      error_message = "Galera and PXC parameters require a high-availability topology."
    }
    precondition {
      condition = length(setintersection(
        local.engine_option_names, setunion(keys(var.options), keys(var.galera_options))
      )) == 0
      error_message = "Do not duplicate typed MySQL or TLS fields in options or galera_options."
    }
    precondition {
      condition = alltrue([
        for volume in [var.root_volume, var.data_volume] :
        volume.size > 0 && floor(volume.size) == volume.size &&
        (volume.iops == null ? volume.type != "io2" : volume.type == "io2" && volume.iops > 0 && floor(volume.iops) == volume.iops)
      ])
      error_message = "Volume sizes must be positive integers. Positive integer IOPS are required for io2 and omitted for other volume types."
    }
    precondition {
      condition = var.auto_disk_expansion == null ? true : (
        var.auto_disk_expansion.condition_value >= 70 && var.auto_disk_expansion.condition_value <= 90 &&
        floor(var.auto_disk_expansion.condition_value) == var.auto_disk_expansion.condition_value &&
        var.auto_disk_expansion.max_size_gb > var.data_volume.size && var.auto_disk_expansion.max_size_gb % 8 == 0
      )
      error_message = "Auto expansion requires an integer threshold of 70–90 and a maximum larger than the data volume in multiples of 8 GiB."
    }
    precondition {
      condition = try(var.backup_settings.enabled, false) ? alltrue([
        for value in [var.backup_settings.bucket_name, var.backup_settings.user_login, var.backup_settings.start_time] :
        try(trimspace(value) != "", false)
      ]) : true
      error_message = "Enabled backups require bucket_name, user_login, and start_time."
    }
    precondition {
      condition     = (var.user_data == null) == (var.user_data_content_type == null)
      error_message = "Set user_data and user_data_content_type together."
    }
  }
}
