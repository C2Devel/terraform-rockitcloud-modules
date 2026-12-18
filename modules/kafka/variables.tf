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
  description = "Kafka engine version supported by the selected provider and K2 region."
  type        = string
  nullable    = false

  validation {
    condition     = trimspace(var.engine_version) != ""
    error_message = "engine_version must be non-empty."
  }
}

variable "topology" {
  description = "Use combined broker/coordinator nodes or dedicated coordinator nodes."
  type        = string
  default     = "combined"
  nullable    = false

  validation {
    condition     = contains(["combined", "dedicated"], var.topology)
    error_message = "topology must be combined or dedicated."
  }
}

variable "broker_count" {
  description = "Number of brokers. With supplied ENIs, defaults to the ENI count minus any dedicated coordinators. With subnets, defaults to one combined broker or three dedicated brokers."
  type        = number
  default     = null
}

variable "instance_type" {
  description = "K2 instance type for broker nodes."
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
  description = "Existing network interface IDs, one per VM including dedicated coordinators. The interfaces must be available when the service is created."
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
  description = "Whether K2 should delete the service network interfaces when destroying the service. When unset, interfaces created by K2 are deleted and pre-created interfaces are retained."
  type        = bool
  default     = null
}

variable "root_volume" {
  description = "Broker boot volume. Defaults to 32 GiB of gp2."
  type = object({
    type = optional(string, "gp2")
    size = optional(number, 32)
    iops = optional(number)
  })
  default  = {}
  nullable = false
}

variable "data_volume" {
  description = "Broker data volume type, size in GiB, and IOPS for io2."
  type = object({
    type = string
    size = number
    iops = optional(number)
  })
  nullable = false
}

variable "coordinator" {
  description = "VM and disk profile shared by the three dedicated coordinators. The boot volume defaults to 32 GiB of gp2."
  type = object({
    instance_type = string
    data_volume = object({
      type = string
      size = number
      iops = optional(number)
    })
    root_volume = optional(object({
      type = optional(string, "gp2")
      size = optional(number, 32)
      iops = optional(number)
    }), {})
  })
  default = null

  validation {
    condition     = var.coordinator == null ? true : try(trimspace(var.coordinator.instance_type) != "", false)
    error_message = "coordinator.instance_type must be non-empty."
  }
}

variable "auto_disk_expansion" {
  description = "Enable the service-wide data volume expansion policy."
  type        = bool
  default     = false

  validation {
    condition     = var.auto_disk_expansion != null
    error_message = "Set auto_disk_expansion to true or false."
  }
}

variable "auto_disk_expansion_settings" {
  description = "Disk utilization threshold and maximum size in GiB when expansion is enabled. The default maximum allows one 20% growth step above the broker disk size rounded up to 8 GiB."
  type = object({
    condition_value = optional(number, 80)
    max_size_gb     = optional(number)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(range(70, 91), var.auto_disk_expansion_settings.condition_value)
    error_message = "auto_disk_expansion_settings.condition_value must be an integer from 70 to 90."
  }

  validation {
    condition = var.auto_disk_expansion_settings.max_size_gb == null ? true : (
      var.auto_disk_expansion_settings.max_size_gb > 0 && var.auto_disk_expansion_settings.max_size_gb % 8 == 0
    )
    error_message = "auto_disk_expansion_settings.max_size_gb must be a positive multiple of 8 GiB."
  }
}

variable "monitoring" {
  description = "Prometheus integration mode. Defaults to disabled."
  type        = string
  default     = "disabled"

  validation {
    condition     = var.monitoring == null ? false : contains(["enabled", "disabled"], var.monitoring)
    error_message = "Set monitoring to enabled or disabled, or omit it to use disabled."
  }
}

variable "monitoring_settings" {
  description = "Prometheus service ID and optional labels. The monitoring service must be in the same project and VPC."
  type = object({
    monitor_by        = optional(string)
    monitoring_labels = optional(map(string), {})
  })
  default  = {}
  nullable = false

  validation {
    condition = (
      (var.monitoring_settings.monitor_by == null ? true : trimspace(var.monitoring_settings.monitor_by) != "") &&
      alltrue([
        for key, value in var.monitoring_settings.monitoring_labels :
        can(regex("^[A-Za-z0-9_]{1,64}$", key)) && can(regex("^[[:ascii:]]*$", value))
      ])
    )
    error_message = "monitoring_settings.monitor_by must be non-empty when supplied. Label keys must contain 1 to 64 ASCII letters, digits, or underscores. Label values must be ASCII strings."
  }
}

variable "logging" {
  description = "ELK integration mode. Defaults to disabled."
  type        = string
  default     = "disabled"

  validation {
    condition     = var.logging == null ? false : contains(["enabled", "disabled"], var.logging)
    error_message = "Set logging to enabled or disabled, or omit it to use disabled."
  }
}

variable "logging_settings" {
  description = "Log receiver service ID and optional log record tags. The receiver must be in the same project and VPC."
  type = object({
    log_to       = optional(string)
    logging_tags = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition = (
      (var.logging_settings.log_to == null ? true : trimspace(var.logging_settings.log_to) != "") &&
      alltrue([
        for tag in var.logging_settings.logging_tags :
        # Each unpadded base64 digit represents six bits of the UTF-8 input.
        tag == null ? false : tag != "" && floor(length(trim(base64encode(tag), "=")) * 3 / 4) <= 256
      ])
    )
    error_message = "logging_settings.log_to must be non-empty when supplied. Log record tags must be 1 to 256 UTF-8 bytes."
  }
}

variable "options" {
  description = "Additional Kafka options passed to the provider with their original API keys and string values."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key, value in var.options : trimspace(key) != "" && value != null])
    error_message = "options must use non-empty Kafka API keys and non-null string values."
  }

  validation {
    condition     = !contains(keys(var.options), "tls")
    error_message = "Kafka TLS is a service parameter. Setting options.tls cannot configure it. Explicit TLS selection requires provider support for tls_enabled."
  }
}

variable "tls_enabled" {
  description = "Reserved Kafka TLS setting. Leave unset to use K2's behavior."
  type        = bool
  default     = null

  validation {
    condition     = var.tls_enabled == null
    error_message = "Setting tls_enabled requires Kafka TLS support in the RockitCloud provider. Leave tls_enabled unset."
  }
}

variable "maintenance_window" {
  description = "Reserved PaaS maintenance window."
  type = object({
    day_of_week = string
    hour        = number
  })
  default = null

  validation {
    condition     = var.maintenance_window == null
    error_message = "maintenance_window requires PaaS maintenance scheduling support in the RockitCloud provider."
  }
}

variable "tags" {
  description = "Reserved PaaS service tags, including Name."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) == 0
    error_message = "tags requires PaaS service tagging support in the RockitCloud provider."
  }
}
