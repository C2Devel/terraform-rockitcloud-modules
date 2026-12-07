variable "name" {
  description = "PaaS service name."
  type        = string
  nullable    = false
}

variable "vpc_id" {
  description = "VPC containing the selected network and security groups."
  type        = string
  nullable    = false
}

variable "instance_type" {
  description = "Instance type for database nodes."
  type        = string
  nullable    = false
}

variable "ssh_key_name" {
  description = "Existing SSH key pair name."
  type        = string
  nullable    = false
}

variable "vendor" {
  description = "Database engine vendor."
  type        = string
  nullable    = false
}

variable "engine_version" {
  description = "Database engine version."
  type        = string
  nullable    = false
}

variable "security_group_ids" {
  description = "Existing security groups in the service VPC."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.security_group_ids) > 0
    error_message = "At least one security group is required."
  }
}

variable "subnet_ids" {
  description = "Existing subnet ids."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "network_interface_ids" {
  description = "Existing network interface ids."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(distinct(var.network_interface_ids)) == length(var.network_interface_ids)
    error_message = "Supply distinct network interface IDs, one per service node."
  }
}

variable "root_volume" {
  description = "Volume type and size in GiB, with IOPS for io2."
  type = object({
    type = string
    size = number
    iops = optional(number)
  })
  nullable = false
}

variable "data_volume" {
  description = "Volume type and size in GiB, with IOPS for io2."
  type = object({
    type = string
    size = number
    iops = optional(number)
  })
  nullable = false
}

variable "topology" {
  description = "One of standalone, ha, or arbitrator."
  type        = string
  default     = "standalone"
  nullable    = false

  validation {
    condition     = contains(["standalone", "ha", "arbitrator"], var.topology)
    error_message = "topology must be standalone, ha, or arbitrator."
  }
}

variable "options" {
  description = "Additional MySQL options using names accepted by the selected engine."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "galera_options" {
  description = "Additional Galera provider options using names accepted by the selected engine."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "mysql_parameters" {
  description = "Typed MySQL and Galera engine parameters."
  type = object({
    bin_log_enabled                = optional(bool)
    binlog_retention_days          = optional(number)
    connect_timeout                = optional(number)
    gcache_size                    = optional(number)
    gcs_fc_factor                  = optional(number)
    gcs_fc_limit                   = optional(number)
    gcs_fc_master_slave            = optional(bool)
    gcs_fc_single_primary          = optional(bool)
    innodb_buffer_pool_instances   = optional(number)
    innodb_buffer_pool_size        = optional(number)
    innodb_change_buffering        = optional(string)
    innodb_flush_log_at_trx_commit = optional(number)
    innodb_io_capacity             = optional(number)
    innodb_io_capacity_max         = optional(number)
    innodb_log_file_size           = optional(number)
    innodb_log_files_in_group      = optional(number)
    innodb_purge_threads           = optional(number)
    innodb_thread_concurrency      = optional(number)
    innodb_strict_mode             = optional(string)
    innodb_sync_array_size         = optional(number)
    max_allowed_packet             = optional(number)
    max_connect_errors             = optional(number)
    max_connections                = optional(number)
    max_heap_table_size            = optional(number)
    pxc_strict_mode                = optional(string)
    table_open_cache               = optional(number)
    thread_cache_size              = optional(number)
    tmp_table_size                 = optional(number)
    transaction_isolation          = optional(string)
    wait_timeout                   = optional(number)
  })
  default  = {}
  nullable = false
}

variable "auto_disk_expansion" {
  description = "Optional auto disk expansion configuration."
  type = object({
    enabled         = optional(bool, true)
    condition_value = number
    max_size_gb     = number
  })
  default = null
}

variable "backup_settings" {
  description = "Optional backup settings configuration."
  type = object({
    enabled            = optional(bool, false)
    bucket_name        = optional(string)
    user_login         = optional(string)
    start_time         = optional(string)
    expiration_days    = optional(number)
    notification_email = optional(string)
  })
  default = null
}

variable "monitoring" {
  description = "Optional monitoring configuration."
  type = object({
    monitor_by        = string
    monitoring_labels = optional(map(string))
  })
  default = null
}

variable "logging" {
  description = "Optional logging configuration."
  type = object({
    log_to       = string
    logging_tags = optional(set(string))
  })
  default = null
}

variable "tls" {
  description = "Optional tls configuration."
  type = object({
    enabled = bool
    enforce = optional(bool)
  })
  default = null
}

variable "timeouts" {
  description = "Optional timeouts configuration."
  type = object({
    create = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null
}

variable "users" {
  description = "MySQL accounts keyed by stable configuration keys."
  type = map(object({
    name              = string
    host              = optional(string)
    global_privileges = optional(set(string))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(distinct(values(var.users)[*].name)) == length(var.users)
    error_message = "Each SQL user name must be unique, including users with different hosts."
  }

  validation {
    condition     = alltrue([for user in var.users : user.host != "%"])
    error_message = "Omit host to use the service default (%). K2 rejects an explicit % host."
  }
}

variable "user_passwords" {
  description = "Passwords keyed by the same keys as users."
  type        = map(string)
  sensitive   = true
  default     = {}
  nullable    = false
}

variable "databases" {
  description = "Databases and grants keyed by user configuration key."
  type = map(object({
    name           = string
    charset        = optional(string)
    collate        = optional(string)
    backup_enabled = optional(bool)
    backup_id      = optional(string)
    backup_db_name = optional(string)
    users = optional(map(object({
      privileges = optional(set(string))
      options    = optional(set(string))
    })), {})
  }))
  default  = {}
  nullable = false
}

variable "user_data" {
  description = "User data."
  type        = string
  default     = null
}

variable "user_data_content_type" {
  description = "User data content type."
  type        = string
  default     = null
}

variable "display_name" {
  description = "Display name."
  type        = string
  default     = null
}

variable "tags" {
  description = "Reserved for PaaS service tags."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "load_balancers" {
  description = "Reserved for PaaS service load balancers."
  type = object({
    internal = optional(object({
      enabled  = bool
      dns_name = optional(string)
    }))
    external = optional(object({
      enabled  = bool
      dns_name = optional(string)
    }))
  })
  default = null
}

variable "delete_interfaces_on_destroy" {
  description = "Delete service interfaces on destroy."
  type        = bool
  default     = false
  nullable    = false
}
