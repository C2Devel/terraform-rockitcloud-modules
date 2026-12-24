variable "name" {
  description = "Unique K2 service name."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,18}[a-z0-9]$", var.name))
    error_message = "name must be 3 to 20 characters, start and end with a lowercase Latin letter or digit, and use only lowercase Latin letters, digits, dots, and hyphens."
  }
}

variable "engine_version" {
  description = "MongoDB engine version available in the selected K2 region."
  type        = string
  nullable    = false

  validation {
    condition     = trimspace(var.engine_version) != ""
    error_message = "engine_version must be non-empty."
  }
}

variable "topology" {
  description = "Service topology: standalone, arbitrator, or replica_set."
  type        = string
  default     = "standalone"
  nullable    = false

  validation {
    condition     = contains(["standalone", "arbitrator", "replica_set"], var.topology)
    error_message = "topology must be standalone, arbitrator, or replica_set."
  }
}

variable "node_count" {
  description = "Number of data nodes for replica_set. Defaults to the number of supplied ENIs or to three with subnet placement."
  type        = number
  default     = null

  validation {
    condition     = var.node_count == null ? true : contains([3, 4, 5, 6], var.node_count)
    error_message = "node_count must be an integer from 3 to 6."
  }
}

variable "instance_type" {
  description = "K2 instance type for MongoDB data nodes."
  type        = string
  nullable    = false

  validation {
    condition     = trimspace(var.instance_type) != ""
    error_message = "instance_type must be non-empty."
  }
}

variable "ssh_key_name" {
  description = "Name of an existing K2 SSH key pair."
  type        = string
  default     = null

  validation {
    condition     = var.ssh_key_name == null ? true : trimspace(var.ssh_key_name) != ""
    error_message = "ssh_key_name must be non-empty when supplied."
  }
}

variable "subnet_ids" {
  description = "Existing subnet IDs. Supply one subnet for standalone, or one subnet or three subnets in distinct zones for high availability."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition = (
      length(distinct(var.subnet_ids)) == length(var.subnet_ids) &&
      alltrue([for id in var.subnet_ids : try(trimspace(id) != "", false)])
    )
    error_message = "subnet_ids must contain unique, non-empty IDs."
  }
}

variable "network_interface_ids" {
  description = "Existing network interface IDs, one per VM. The interfaces must be available when the service is created."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition = (
      length(distinct(var.network_interface_ids)) == length(var.network_interface_ids) &&
      alltrue([for id in var.network_interface_ids : try(trimspace(id) != "", false)])
    )
    error_message = "network_interface_ids must contain unique, non-empty IDs."
  }
}

variable "security_group_ids" {
  description = "Existing security group IDs in the service VPC."
  type        = list(string)
  nullable    = false

  validation {
    condition = (
      length(var.security_group_ids) > 0 &&
      length(distinct(var.security_group_ids)) == length(var.security_group_ids) &&
      alltrue([for id in var.security_group_ids : try(trimspace(id) != "", false)])
    )
    error_message = "security_group_ids must contain at least one ID and all IDs must be unique and non-empty."
  }
}

variable "delete_interfaces_on_destroy" {
  description = "Whether K2 should delete the service network interfaces when destroying the service."
  type        = bool
  default     = false
  nullable    = false
}

variable "root_volume" {
  description = "Boot volume type, size in GiB, and optional io2 IOPS."
  type = object({
    type = optional(string, "gp2")
    size = optional(number, 32)
    iops = optional(number)
  })
  default  = {}
  nullable = false

  validation {
    condition = (
      contains(["gp2", "io2"], var.root_volume.type) &&
      var.root_volume.size >= 8 && var.root_volume.size % 8 == 0 &&
      (var.root_volume.iops == null ? var.root_volume.type != "io2" : (
        var.root_volume.type == "io2" &&
        var.root_volume.iops >= 100 && var.root_volume.iops <= min(var.root_volume.size * 50, 50000) &&
        floor(var.root_volume.iops) == var.root_volume.iops
      ))
    )
    error_message = "root_volume requires type gp2 or io2 and a size of at least 8 GiB in multiples of 8. For io2, supply integer iops from 100 to min(size * 50, 50000). Omit iops for gp2."
  }
}

variable "data_volume" {
  description = "Data volume type, size in GiB, and optional io2 IOPS."
  type = object({
    type = string
    size = number
    iops = optional(number)
  })
  nullable = false

  validation {
    condition = try(
      contains(["gp2", "io2"], var.data_volume.type) &&
      var.data_volume.size >= 8 && var.data_volume.size % 8 == 0 &&
      (var.data_volume.iops == null ? var.data_volume.type != "io2" : (
        var.data_volume.type == "io2" &&
        var.data_volume.iops >= 100 && var.data_volume.iops <= min(var.data_volume.size * 50, 50000) &&
        floor(var.data_volume.iops) == var.data_volume.iops
      )),
      false,
    )
    error_message = "data_volume requires type gp2 or io2 and a size of at least 8 GiB in multiples of 8. For io2, supply integer iops from 100 to min(size * 50, 50000). Omit iops for gp2."
  }
}

variable "auto_disk_expansion" {
  description = "Automatic data volume expansion settings. condition_value is a percentage and max_size_gb is in GiB."
  type = object({
    enabled         = optional(bool, true)
    condition_value = number
    max_size_gb     = number
  })
  default = null

  validation {
    condition = var.auto_disk_expansion == null ? true : try(
      contains(range(70, 91), var.auto_disk_expansion.condition_value) &&
      var.auto_disk_expansion.max_size_gb >= 8 &&
      var.auto_disk_expansion.max_size_gb % 8 == 0,
      false,
    )
    error_message = "auto_disk_expansion requires an integer threshold from 70 to 90 and a positive maximum in multiples of 8 GiB."
  }
}

variable "parameters" {
  description = "MongoDB settings. Omitted fields use K2 and provider defaults."
  type = object({
    maxconns                      = optional(number)
    profile                       = optional(string)
    slowms                        = optional(number)
    quiet                         = optional(bool)
    verbositylevel                = optional(string)
    journal_commit_interval       = optional(number)
    storage_engine_cache_size_gib = optional(number)
  })
  default  = {}
  nullable = false

  validation {
    condition = var.parameters.maxconns == null ? true : (
      var.parameters.maxconns >= 10 && var.parameters.maxconns <= 51200 &&
      floor(var.parameters.maxconns) == var.parameters.maxconns
    )
    error_message = "parameters.maxconns must be an integer from 10 to 51200."
  }

  validation {
    condition     = var.parameters.profile == null ? true : contains(["off", "slowOp", "all"], var.parameters.profile)
    error_message = "parameters.profile must be off, slowOp, or all."
  }

  validation {
    condition = var.parameters.slowms == null ? true : (
      var.parameters.slowms >= 0 && var.parameters.slowms <= 36000000 &&
      floor(var.parameters.slowms) == var.parameters.slowms
    )
    error_message = "parameters.slowms must be an integer from 0 to 36000000 milliseconds."
  }

  validation {
    condition     = var.parameters.verbositylevel == null ? true : can(regex("^v{1,5}$", var.parameters.verbositylevel))
    error_message = "parameters.verbositylevel must be one to five lowercase v characters. Omit it to use level zero."
  }

  validation {
    condition = var.parameters.journal_commit_interval == null ? true : (
      var.parameters.journal_commit_interval >= 1 && var.parameters.journal_commit_interval <= 500 &&
      floor(var.parameters.journal_commit_interval) == var.parameters.journal_commit_interval
    )
    error_message = "parameters.journal_commit_interval must be an integer from 1 to 500 milliseconds."
  }

  validation {
    condition = var.parameters.storage_engine_cache_size_gib == null ? true : (
      var.parameters.storage_engine_cache_size_gib >= 0.25 && var.parameters.storage_engine_cache_size_gib <= 100000
    )
    error_message = "parameters.storage_engine_cache_size_gib must be from 0.25 to 100000 GiB."
  }
}

variable "options" {
  description = "Additional MongoDB options as string values with camelCase keys or dotted camelCase paths. Use dedicated inputs for built-in settings."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition = alltrue([
      for key, value in var.options : can(regex("^[a-z][A-Za-z0-9]*([.][a-z][A-Za-z0-9]*)*$", key)) && value != null
    ])
    error_message = "options must use camelCase keys or dotted camelCase paths and non-null string values."
  }

  validation {
    condition     = !contains(keys(var.options), "slowOpSampleRate")
    error_message = "Use operationProfiling.slowOpSampleRate in options. K2 rolled back the MongoDB update when given the short key slowOpSampleRate."
  }
}

variable "monitoring" {
  description = "Prometheus service ID and optional labels. The monitoring service must be in the same project and VPC."
  type = object({
    monitor_by        = string
    monitoring_labels = optional(map(string), {})
  })
  default = null

  validation {
    condition = var.monitoring == null ? true : (
      try(trimspace(var.monitoring.monitor_by) != "", false) &&
      alltrue([
        for key, value in var.monitoring.monitoring_labels :
        can(regex("^[A-Za-z0-9_]{1,64}$", key)) && can(regex("^[[:ascii:]]*$", value))
      ])
    )
    error_message = "monitoring requires a service ID. Label keys must contain 1 to 64 ASCII letters, digits, or underscores. Label values must be ASCII strings."
  }
}

variable "logging" {
  description = "Log receiver service ID and optional log record tags. The receiver must be in the same project and VPC."
  type = object({
    log_to       = string
    logging_tags = optional(set(string), [])
  })
  default = null

  validation {
    condition = var.logging == null ? true : (
      try(trimspace(var.logging.log_to) != "", false) &&
      alltrue([for tag in var.logging.logging_tags : try(length(tag) >= 1 && length(tag) <= 256, false)])
    )
    error_message = "logging requires a service ID and log record tags of 1 to 256 characters."
  }
}

variable "backup_settings" {
  description = "Daily backup schedule in Moscow time. Use enabled = false to disable an existing schedule."
  type = object({
    enabled            = bool
    bucket_name        = optional(string)
    user_login         = optional(string)
    start_time         = optional(string)
    expiration_days    = optional(number)
    notification_email = optional(string)
  })
  default = null

  validation {
    condition = var.backup_settings == null ? true : (
      var.backup_settings.enabled != null &&
      (var.backup_settings.enabled == true ? (
        try(trimspace(var.backup_settings.bucket_name) != "", false) &&
        try(trimspace(var.backup_settings.user_login) != "", false) &&
        var.backup_settings.start_time != null
      ) : true)
    )
    error_message = "backup_settings requires enabled. An enabled schedule also requires bucket_name, user_login, and start_time."
  }

  validation {
    condition = try(var.backup_settings.start_time, null) == null ? true : (
      can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", var.backup_settings.start_time))
    )
    error_message = "backup_settings.start_time must use 24-hour HH:MM format in Moscow time."
  }

  validation {
    condition = try(var.backup_settings.expiration_days, null) == null ? true : (
      var.backup_settings.expiration_days >= 1 && var.backup_settings.expiration_days <= 3650 &&
      floor(var.backup_settings.expiration_days) == var.backup_settings.expiration_days
    )
    error_message = "backup_settings.expiration_days must be an integer from 1 to 3650."
  }
}

variable "users" {
  description = "Names of MongoDB users managed by the service."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition = alltrue([
      for name in var.users : can(regex("^[A-Za-z][A-Za-z0-9_]{0,62}$", name)) && !contains(["admin", "root"], name)
    ])
    error_message = "User names must start with a Latin letter and contain at most 63 letters, digits, or underscores. admin and root are reserved."
  }
}

variable "user_passwords" {
  description = "Sensitive password map keyed by the names in users. Passwords are stored in Terraform state."
  type        = map(string)
  default     = {}
  nullable    = false
  sensitive   = true

  validation {
    condition = alltrue([
      for password in values(var.user_passwords) : try(
        password != "" && length(regexall("[`'\"\\\\]", password)) == 0,
        false,
      )
    ])
    error_message = "User passwords must be non-empty and cannot contain single quotes, double quotes, backticks, or backslashes."
  }
}

variable "databases" {
  description = "MongoDB databases keyed by name, with backup selection and roles keyed by user name."
  type = map(object({
    backup_enabled = optional(bool, false)
    grants         = optional(map(set(string)), {})
    # Keep restore requests visible to validation during Terraform object conversion.
    backup_id      = optional(string)
    backup_db_name = optional(string)
    backupId       = optional(string)
    backupDbName   = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for name, database in var.databases : can(regex("^[A-Za-z][A-Za-z0-9_]{0,62}$", name)) && lower(name) != "admin" && database != null
    ])
    error_message = "Database names must start with a Latin letter and contain at most 63 letters, digits, or underscores. All capitalizations of admin are reserved, and every database must have an object value."
  }

  validation {
    condition = length(distinct([for name in keys(var.databases) : lower(name)])) == length(var.databases)
    error_message = "Database names must be unique regardless of case. Rename the conflicting names ${join(", ", flatten([
      for names in values({ for name in keys(var.databases) : lower(name) => name... }) : names if length(names) > 1
    ]))}."
  }

  validation {
    condition = alltrue([
      for database in var.databases : database == null ? true : (
        database.backup_id == null && database.backup_db_name == null &&
        database.backupId == null && database.backupDbName == null
      )
    ])
    error_message = "Restoring a MongoDB database from a backup requires provider support. RockitCloud 26.2.6 cannot use backup_id or backup_db_name (backupId or backupDbName)."
  }

  validation {
    condition = alltrue(flatten([
      for database in values(var.databases) : [
        for roles in try(database.grants, {}) : try(
          length(roles) > 0 && length(setsubtract(roles, ["read", "readWrite", "dbAdmin", "dbOwner"])) == 0,
          false,
        )
      ]
    ]))
    error_message = "Each database grant must contain at least one role from read, readWrite, dbAdmin, and dbOwner."
  }
}

variable "replica_set_name" {
  description = "Reserved replica set name. RockitCloud does not expose this argument for MongoDB."
  type        = string
  default     = null

  validation {
    condition     = var.replica_set_name == null
    error_message = "replica_set_name requires MongoDB replica set name support in the RockitCloud provider. Leave it unset with RockitCloud 26.2.6."
  }
}

variable "tls" {
  description = "Reserved MongoDB TLS settings. RockitCloud does not expose these arguments."
  type = object({
    enabled = bool
    enforce = bool
  })
  default = null

  validation {
    condition     = var.tls == null
    error_message = "tls requires MongoDB TLS support in the RockitCloud provider. Leave it unset with RockitCloud 26.2.6."
  }
}

variable "maintenance_window" {
  description = "Reserved maintenance window. RockitCloud does not expose this argument for MongoDB."
  type = object({
    day_of_week = string
    hour        = number
  })
  default = null

  validation {
    condition     = var.maintenance_window == null
    error_message = "maintenance_window requires PaaS maintenance scheduling support in the RockitCloud provider. Leave it unset with RockitCloud 26.2.6."
  }
}

variable "tags" {
  description = "Reserved service tags. RockitCloud does not expose this argument for MongoDB."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) == 0
    error_message = "tags requires PaaS service tagging support in the RockitCloud provider. Leave it empty with RockitCloud 26.2.6."
  }
}
