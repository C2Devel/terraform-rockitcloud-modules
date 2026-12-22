variable "name" {
  description = "Unique name of the Redis service."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,18}[a-z0-9]$", var.name))
    error_message = "name must contain 3 to 20 lowercase letters, digits, dots, or hyphens and start and end with a letter or digit."
  }
}

variable "service_class" {
  description = "K2 catalog class for Redis, either cacher or database."
  type        = string
  default     = "cacher"
  nullable    = false

  validation {
    condition     = contains(["cacher", "database"], var.service_class)
    error_message = "service_class must be cacher or database."
  }
}

variable "topology" {
  description = "Redis topology. Choose standalone, sentinel_3, native_3, or native_6."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["standalone", "sentinel_3", "native_3", "native_6"], var.topology)
    error_message = "topology must be standalone, sentinel_3, native_3, or native_6."
  }
}

variable "engine_version" {
  description = "Redis version available in the selected K2 environment."
  type        = string
  nullable    = false

  validation {
    condition     = trimspace(var.engine_version) != ""
    error_message = "engine_version must be a non-empty Redis version."
  }
}

variable "instance_type" {
  description = "Instance type for the Redis nodes."
  type        = string
  nullable    = false

  validation {
    condition     = trimspace(var.instance_type) != ""
    error_message = "instance_type must be a non-empty instance type."
  }
}

variable "subnet_ids" {
  description = "Subnet IDs. Provide either subnet_ids or network_interface_ids."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition = length(distinct(var.subnet_ids)) == length(var.subnet_ids) && alltrue([
      for id in var.subnet_ids : try(trimspace(id) != "", false)
    ])
    error_message = "subnet_ids must contain distinct, non-empty IDs."
  }
}

variable "network_interface_ids" {
  description = "Network interface IDs. Provide one available interface per node at creation."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition = length(distinct(var.network_interface_ids)) == length(var.network_interface_ids) && alltrue([
      for id in var.network_interface_ids : try(trimspace(id) != "", false)
    ])
    error_message = "network_interface_ids must contain distinct, non-empty IDs."
  }
}

variable "security_group_ids" {
  description = "Security group IDs in the same VPC as the service network."
  type        = list(string)
  nullable    = false

  validation {
    condition = length(var.security_group_ids) > 0 && length(distinct(var.security_group_ids)) == length(var.security_group_ids) && alltrue([
      for id in var.security_group_ids : try(trimspace(id) != "", false)
    ])
    error_message = "security_group_ids must contain at least one ID. IDs must be distinct and non-empty."
  }
}

variable "delete_interfaces_on_destroy" {
  description = "Whether K2 deletes service network interfaces when it deletes the service. If omitted, K2-created interfaces are deleted and interfaces supplied through network_interface_ids are preserved."
  type        = bool
  default     = null
}

variable "ssh_key_name" {
  description = "Name of an existing SSH key pair."
  type        = string
  default     = null
}

variable "root_volume" {
  description = "Root volume type, size in GiB, and IOPS for io2."
  type = object({
    type = string
    size = number
    iops = optional(number)
  })
  default  = { type = "st2", size = 32 }
  nullable = false
}

variable "data_volume" {
  description = "Data volume type, size in GiB, and IOPS for io2."
  type = object({
    type = string
    size = number
    iops = optional(number)
  })
  nullable = false
}

variable "auto_disk_expansion" {
  description = "Automatic data volume expansion with a usage threshold in percent and a maximum size in GiB."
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

variable "persistence_rdb" {
  description = "Whether to enable RDB snapshots."
  type        = bool
  default     = true
  nullable    = false
}

variable "persistence_aof" {
  description = "Whether to enable the append-only file."
  type        = bool
  default     = false
  nullable    = false
}

variable "password" {
  description = "Optional Redis password. Terraform stores the value in state."
  type        = string
  default     = null
  sensitive   = true

  validation {
    condition = var.password == null ? true : (
      length(var.password) >= 8 && length(var.password) <= 128 &&
      alltrue([for character in ["'", "\"", "\u0060", "\\", "#"] : !strcontains(var.password, character)])
    )
    error_message = "password must contain 8 to 128 characters and cannot contain quotes, backticks, backslashes, or hash signs."
  }
}

variable "parameters" {
  description = "Redis settings. Set databases only for standalone. maxmemory_mib is reserved for future provider support."
  type = object({
    databases        = optional(number)
    maxmemory_mib    = optional(number)
    maxmemory_policy = optional(string, "noeviction")
    timeout          = optional(number, 0)
    tcp_backlog      = optional(number, 511)
    tcp_keepalive    = optional(number, 300)
  })
  default  = {}
  nullable = false

  validation {
    condition = var.parameters.databases == null ? true : (
      var.parameters.databases >= 1 && var.parameters.databases <= 2147483647 &&
      floor(var.parameters.databases) == var.parameters.databases
    )
    error_message = "parameters.databases must be an integer from 1 to 2147483647."
  }

  validation {
    condition     = var.parameters.maxmemory_mib == null
    error_message = "The RockitCloud provider schema used by this module does not support parameters.maxmemory_mib."
  }

  validation {
    condition = contains([
      "noeviction", "allkeys-lru", "allkeys-lfu", "allkeys-random",
      "volatile-lru", "volatile-lfu", "volatile-random", "volatile-ttl",
    ], var.parameters.maxmemory_policy)
    error_message = "parameters.maxmemory_policy must be a supported Redis eviction policy."
  }

  validation {
    condition = (
      var.parameters.timeout >= 0 && var.parameters.timeout <= 2147483647 &&
      floor(var.parameters.timeout) == var.parameters.timeout
    )
    error_message = "parameters.timeout must be an integer from 0 to 2147483647 seconds."
  }

  validation {
    condition = (
      var.parameters.tcp_backlog >= 1 && var.parameters.tcp_backlog <= 4096 &&
      floor(var.parameters.tcp_backlog) == var.parameters.tcp_backlog
    )
    error_message = "parameters.tcp_backlog must be an integer from 1 to 4096."
  }

  validation {
    condition = (
      var.parameters.tcp_keepalive >= 0 &&
      floor(var.parameters.tcp_keepalive) == var.parameters.tcp_keepalive
    )
    error_message = "parameters.tcp_keepalive must be a non-negative integer in seconds."
  }
}

variable "options" {
  description = "Advanced Redis directives with camelCase keys and string values."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition = alltrue([
      for key, value in var.options : can(regex("^[a-z][a-zA-Z0-9]*$", key)) && value != null
    ])
    error_message = "options requires camelCase directive names starting with a lowercase letter, containing only ASCII letters and digits, and non-null string values."
  }
}

variable "monitoring" {
  description = "Prometheus service ID in the same project and VPC, with optional metric labels."
  type = object({
    monitor_by        = string
    monitoring_labels = optional(map(string))
  })
  default = null

  validation {
    condition     = var.monitoring == null ? true : try(trimspace(var.monitoring.monitor_by) != "", false)
    error_message = "monitoring requires a non-empty monitor_by service ID."
  }

  validation {
    condition = var.monitoring == null ? true : alltrue([
      for key, value in coalesce(var.monitoring.monitoring_labels, {}) :
      can(regex("^[a-zA-Z0-9_]{1,64}$", key)) && can(regex("^[[:ascii:]]*$", value))
    ])
    error_message = "Monitoring label names must contain 1 to 64 ASCII letters, digits, or underscores. Label values must be ASCII strings."
  }
}

variable "logging" {
  description = "ELK service ID in the same project and VPC, with optional log tags."
  type = object({
    log_to       = string
    logging_tags = optional(set(string))
  })
  default = null

  validation {
    condition     = var.logging == null ? true : try(trimspace(var.logging.log_to) != "", false)
    error_message = "logging requires a non-empty log_to service ID."
  }
}

variable "load_balancers" {
  description = "Reserved configuration for K2-managed internal and external load balancers."
  type = object({
    internal = optional(object({ dns_name = optional(string) }))
    external = optional(object({ dns_name = optional(string) }))
  })
  default = null

  validation {
    condition     = var.load_balancers == null
    error_message = "The RockitCloud provider schema used by this module does not support load_balancers."
  }
}

variable "maintenance_window" {
  description = "Reserved weekly K2 maintenance window."
  type = object({
    day_of_week = string
    hour        = number
  })
  default = null

  validation {
    condition     = var.maintenance_window == null
    error_message = "The RockitCloud provider schema used by this module does not support maintenance_window."
  }
}

variable "tags" {
  description = "Reserved tags for the K2 Redis service."
  type        = map(string)
  default     = null

  validation {
    condition     = var.tags == null
    error_message = "The RockitCloud provider schema used by this module does not support service tags."
  }
}
