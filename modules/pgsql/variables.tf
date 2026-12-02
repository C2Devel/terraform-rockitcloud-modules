variable "name" {
  description = "Unique name of the PostgreSQL service."
  type        = string
  nullable    = false
}

variable "engine_version" {
  description = "PostgreSQL version supported by the selected K2 environment."
  type        = string
  nullable    = false
}

variable "topology" {
  description = "Deployment topology: single, arbitrator, or cluster."
  type        = string
  default     = "single"
  nullable    = false

  validation {
    condition     = contains(["single", "arbitrator", "cluster"], var.topology)
    error_message = "topology must be single, arbitrator, or cluster."
  }
}

variable "node_count" {
  description = "Number of database nodes for the cluster topology. Defaults to 3 for cluster."
  type        = number
  default     = null

  validation {
    condition     = var.node_count == null ? true : contains([3, 4, 5, 6], var.node_count)
    error_message = "node_count must be an integer from 3 to 6."
  }
}

variable "replication_mode" {
  description = "Required for high availability: asynchronous, synchronous, or synchronous_strict."
  type        = string
  default     = null

  validation {
    condition     = var.replication_mode == null ? true : contains(["asynchronous", "synchronous", "synchronous_strict"], var.replication_mode)
    error_message = "replication_mode must be asynchronous, synchronous, or synchronous_strict."
  }
}

variable "instance_type" {
  description = "Instance type for the PostgreSQL nodes."
  type        = string
  nullable    = false
}

variable "subnet_ids" {
  description = "Existing subnet IDs. Provide either subnet_ids or network_interface_ids."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(distinct(var.subnet_ids)) == length(var.subnet_ids)
    error_message = "subnet_ids must contain distinct IDs."
  }
}

variable "network_interface_ids" {
  description = "Existing network interface IDs, one per service node including the arbitrator."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(distinct(var.network_interface_ids)) == length(var.network_interface_ids)
    error_message = "network_interface_ids must contain distinct IDs."
  }
}

variable "security_group_ids" {
  description = "Existing security group IDs in the same VPC as the selected network."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.security_group_ids) > 0
    error_message = "At least one security group is required."
  }
}

variable "root_volume" {
  description = "Root volume type and size in GiB. Set IOPS for io2."
  type = object({
    type = string
    size = number
    iops = optional(number)
  })
  nullable = false
}

variable "data_volume" {
  description = "Data volume type and size in GiB. Set IOPS for io2."
  type = object({
    type = string
    size = number
    iops = optional(number)
  })
  nullable = false
}

variable "auto_disk_expansion" {
  description = "Automatic data volume expansion threshold (percent) and maximum size (GiB). The maximum must exceed the current disk size even when disabling expansion."
  type = object({
    enabled         = optional(bool, true)
    condition_value = number
    max_size_gb     = number
  })
  default = null
}

variable "ssh_key_name" {
  description = "Name of an existing SSH key pair."
  type        = string
  default     = null
}

variable "delete_interfaces_on_destroy" {
  description = "Whether K2 deletes the network interfaces when it deletes the service."
  type        = bool
  default     = false
  nullable    = false
}

variable "user_data" {
  description = "Optional user data for the service instances."
  type        = string
  default     = null
}

variable "user_data_content_type" {
  description = "Content type for user data: cloud-config or x-shellscript."
  type        = string
  default     = null

  validation {
    condition     = var.user_data_content_type == null ? true : contains(["cloud-config", "x-shellscript"], var.user_data_content_type)
    error_message = "user_data_content_type must be cloud-config or x-shellscript."
  }
}

variable "monitoring" {
  description = "Prometheus service ID in the same VPC and optional metric labels."
  type = object({
    monitor_by        = string
    monitoring_labels = optional(map(string))
  })
  default = null
}

variable "logging" {
  description = "Logging service ID in the same VPC and optional tags for log records."
  type = object({
    log_to       = string
    logging_tags = optional(list(string))
  })
  default = null
}

variable "backup_settings" {
  description = "Legacy backup schedule. start_time uses HH:MM in Moscow time."
  type = object({
    enabled            = optional(bool, false)
    bucket_name        = optional(string)
    user_login         = optional(string)
    start_time         = optional(string)
    expiration_days    = optional(number)
    notification_email = optional(string)
  })
  default = null

  validation {
    condition = try(var.backup_settings.enabled, false) ? (
      try(trimspace(var.backup_settings.bucket_name) != "", false) &&
      try(trimspace(var.backup_settings.user_login) != "", false) &&
      can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", var.backup_settings.start_time))
    ) : true
    error_message = "Enabled backups require bucket_name, user_login, and start_time in HH:MM format."
  }

  validation {
    condition = try(var.backup_settings.expiration_days, null) == null ? true : (
      var.backup_settings.expiration_days >= 1 &&
      var.backup_settings.expiration_days <= 3650 &&
      floor(var.backup_settings.expiration_days) == var.backup_settings.expiration_days
    )
    error_message = "backup_settings.expiration_days must be an integer from 1 to 3650."
  }
}

variable "parameters" {
  description = "Typed PostgreSQL parameters. Omitted fields use K2 defaults on creation. wal_buffers is measured in 8 KiB pages."
  type = object({
    autovacuum                       = optional(string)
    autovacuum_max_workers           = optional(number)
    autovacuum_analyze_scale_factor  = optional(number)
    autovacuum_vacuum_scale_factor   = optional(number)
    autovacuum_vacuum_cost_delay     = optional(number)
    autovacuum_vacuum_cost_limit     = optional(number)
    max_connections                  = optional(number)
    effective_io_concurrency         = optional(number)
    max_worker_processes             = optional(number)
    max_parallel_workers             = optional(number)
    max_parallel_workers_per_gather  = optional(number)
    max_parallel_maintenance_workers = optional(number)
    shared_buffers_kib               = optional(number)
    effective_cache_size_kib         = optional(number)
    work_mem_kib                     = optional(number)
    maintenance_work_mem_kib         = optional(number)
    wal_buffers                      = optional(number)
  })
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for limit in [
        { kib = var.parameters.shared_buffers_kib, min = 128, max = 8589934584 },
        { kib = var.parameters.effective_cache_size_kib, min = 8, max = 17179869176 },
        { kib = var.parameters.work_mem_kib, min = 64, max = 2147483647 },
        { kib = var.parameters.maintenance_work_mem_kib, min = 1024, max = 2097152 },
        ] : limit.kib == null ? true : (
        floor(limit.kib) == limit.kib && limit.kib >= limit.min && limit.kib <= limit.max
      )
    ])
    error_message = "Use integer KiB in the K2 ranges: shared_buffers_kib 128..8589934584, effective_cache_size_kib 8..17179869176, work_mem_kib 64..2147483647, maintenance_work_mem_kib 1024..2097152."
  }
}

variable "options" {
  description = "Additional PostgreSQL options using native parameter names and string values."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key in keys(var.options) : !strcontains(key, ".")])
    error_message = "PostgreSQL options keys must not contain dots."
  }

  validation {
    condition     = alltrue([for key in keys(var.options) : lower(key) != "logmindurationstatement"])
    error_message = "Use the native PostgreSQL option log_min_duration_statement. K2 can roll back the entire update when given logMinDurationStatement."
  }
}

variable "users" {
  description = "Managed PostgreSQL users keyed by login name, with optional service-level roles."
  type = map(object({
    roles = optional(set(string), [])

    # Validate known fields that require a future provider release.
    password_encryption = optional(string)
    replication         = optional(bool)
    connection_limit    = optional(number)
    settings            = optional(any)
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for name in keys(var.users) : can(regex("^[A-Za-z][A-Za-z0-9_]{0,30}$", name)) &&
      !contains(["os_admin", "postgres", "replicator", "root"], lower(name))
    ])
    error_message = "Use unreserved PostgreSQL user names of 1 to 31 ASCII letters, digits, or underscores, starting with a letter."
  }

  validation {
    condition = alltrue([
      for user in values(var.users) : user == null ? false : (
        user.password_encryption == null && user.replication == null &&
        user.connection_limit == null && user.settings == null
      )
    ])
    error_message = "Each user requires an object. The provider does not support password_encryption, replication, connection_limit, or settings for managed users."
  }
}

variable "user_passwords" {
  description = "Passwords keyed by user name. Terraform stores passwords in state."
  type        = map(string)
  default     = {}
  nullable    = false
  sensitive   = true

  validation {
    condition = alltrue([
      for password in values(var.user_passwords) :
      password == null ? false : length(password) > 0 && length(regexall("[`'\"\\\\]", password)) == 0
    ])
    error_message = "Passwords must be nonempty and must not contain single or double quotes, backticks, or backslashes."
  }
}

variable "external_user_names" {
  description = "Existing PostgreSQL user names available for database ownership or access."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition = alltrue([
      for name in var.external_user_names : can(regex("^[A-Za-z][A-Za-z0-9_]{0,30}$", name))
    ])
    error_message = "External user names must contain 1 to 31 ASCII letters, digits, or underscores and start with a letter."
  }
}

variable "databases" {
  description = "Managed databases keyed by database name, with ownership, access, extensions, and optional restore settings."
  type = map(object({
    owner          = string
    users          = optional(set(string), [])
    extensions     = optional(set(string), [])
    locale         = optional(string)
    encoding       = optional(string)
    backup_enabled = optional(bool, false)
    backup_id      = optional(string)
    backup_db_name = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for name in keys(var.databases) : can(regex("^[A-Za-z][A-Za-z0-9_]{0,30}$", name)) &&
      !contains(["postgres", "template0", "template1"], lower(name))
    ])
    error_message = "Use unreserved PostgreSQL database names of 1 to 31 ASCII letters, digits, or underscores, starting with a letter."
  }

  validation {
    condition     = alltrue([for database in values(var.databases) : database != null])
    error_message = "Each database requires an object with an owner."
  }
}

variable "timeouts" {
  description = "Optional create, update, and delete timeouts for the service, each user, and each database."
  type = object({
    service = optional(object({
      create = optional(string)
      update = optional(string)
      delete = optional(string)
    }), {})
    user = optional(object({
      create = optional(string)
      update = optional(string)
      delete = optional(string)
    }), {})
    database = optional(object({
      create = optional(string)
      update = optional(string)
      delete = optional(string)
    }), {})
  })
  default  = {}
  nullable = false
}
