# Counts depend on list lengths, so individual IDs can be known after apply.
data "aws_subnet" "selected" {
  count = length(var.subnet_ids)
  id    = local.reserved_settings_unset ? var.subnet_ids[count.index] : null
}

data "aws_network_interface" "selected" {
  count = length(var.network_interface_ids)
  id    = local.reserved_settings_unset ? var.network_interface_ids[count.index] : null
}

data "aws_security_group" "selected" {
  count = length(var.security_group_ids)
  id    = local.reserved_settings_unset ? var.security_group_ids[count.index] : null
}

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
  delete_interfaces_on_destroy = var.delete_interfaces_on_destroy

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

  mongodb {
    class                     = "database"
    version                   = var.engine_version
    maxconns                  = var.parameters.maxconns
    profile                   = var.parameters.profile
    slowms                    = var.parameters.slowms
    quiet                     = var.parameters.quiet
    verbositylevel            = var.parameters.verbositylevel
    journal_commit_interval   = var.parameters.journal_commit_interval
    storage_engine_cache_size = var.parameters.storage_engine_cache_size_gib
    options                   = var.options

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
      for_each = local.user_names
      content {
        name     = user.value
        password = lookup(var.user_passwords, user.value, null)
      }
    }

    dynamic "database" {
      for_each = var.databases
      content {
        name           = database.key
        backup_enabled = database.value.backup_enabled

        dynamic "user" {
          for_each = database.value.grants
          iterator = grant
          content {
            name  = grant.key
            roles = grant.value
          }
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = (length(var.subnet_ids) > 0) != (local.interface_count > 0)
      error_message = "Specify exactly one of subnet_ids and network_interface_ids."
    }

    precondition {
      condition     = var.topology == "replica_set" || var.node_count == null
      error_message = "Specify node_count only for the replica_set topology."
    }

    precondition {
      condition     = var.topology == "replica_set" ? contains([3, 4, 5, 6], local.instance_qty) : true
      error_message = "replica_set requires 3 to 6 nodes, including when the count comes from network_interface_ids."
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
      error_message = "Provide one network interface per VM, including the arbitrator when applicable."
    }

    precondition {
      condition     = length(local.selected_vpc_ids) <= 1
      error_message = "All subnets, network interfaces, and security groups must belong to the same VPC."
    }

    precondition {
      condition     = var.auto_disk_expansion == null ? true : var.auto_disk_expansion.max_size_gb > var.data_volume.size
      error_message = "auto_disk_expansion.max_size_gb must exceed data_volume.size."
    }

    precondition {
      condition     = length(local.conflicting_options) == 0
      error_message = "Use dedicated MongoDB inputs for these options: ${join(", ", local.conflicting_options)}."
    }

    precondition {
      condition     = var.users == toset(local.password_names)
      error_message = "The keys in user_passwords must match users exactly."
    }

    precondition {
      condition     = length(setsubtract(local.grant_users, var.users)) == 0
      error_message = "Database grants must reference names declared in users."
    }

    postcondition {
      condition = local.interface_count == 0 ? true : (
        toset(self.instances[*].interface_id) == toset(var.network_interface_ids)
      )
      error_message = "The interfaces reported by K2 differ from network_interface_ids. RockitCloud 26.2.6 supports selecting interfaces at creation only."
    }
  }
}
