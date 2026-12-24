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
  description = "RabbitMQ engine version available in the selected K2 region."
  type        = string
  nullable    = false

  validation {
    condition     = trimspace(var.engine_version) != ""
    error_message = "engine_version must be non-empty."
  }
}

variable "node_count" {
  description = "Number of RabbitMQ nodes. Defaults to one for subnet placement, or the number of supplied ENIs."
  type        = number
  default     = null
}

variable "instance_type" {
  description = "K2 instance type for RabbitMQ nodes."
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
  description = "Whether K2 should delete the service network interfaces when destroying the service. When unset, interfaces created by K2 are deleted and pre-created interfaces are retained."
  type        = bool
  default     = null
}

variable "root_volume" {
  description = "Boot volume type, size in GiB, and io2 IOPS. Defaults to gp2 with 32 GiB."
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
      var.root_volume.size > 0 && floor(var.root_volume.size) == var.root_volume.size &&
      (var.root_volume.iops == null ? var.root_volume.type != "io2" : (
        var.root_volume.type == "io2" && var.root_volume.iops > 0 && floor(var.root_volume.iops) == var.root_volume.iops
      ))
    )
    error_message = "root_volume requires type gp2 or io2 and a positive integer size in GiB. Supply positive integer IOPS for io2 and omit IOPS for gp2."
  }
}

variable "data_volume" {
  description = "Required data volume type, size in GiB, and io2 IOPS."
  type = object({
    type = string
    size = number
    iops = optional(number)
  })
  nullable = false

  validation {
    condition = try(
      contains(["gp2", "io2"], var.data_volume.type) &&
      var.data_volume.size > 0 && floor(var.data_volume.size) == var.data_volume.size &&
      (var.data_volume.iops == null ? var.data_volume.type != "io2" : (
        var.data_volume.type == "io2" && var.data_volume.iops > 0 && floor(var.data_volume.iops) == var.data_volume.iops
      )),
      false,
    )
    error_message = "data_volume requires type gp2 or io2 and a positive integer size in GiB. Supply positive integer IOPS for io2 and omit IOPS for gp2."
  }
}

variable "auto_disk_expansion" {
  description = "Enable automatic growth of the RabbitMQ data volume."
  type        = bool
  default     = false

  validation {
    condition     = var.auto_disk_expansion != null
    error_message = "Set auto_disk_expansion to true or false."
  }
}

variable "auto_disk_expansion_settings" {
  description = "Disk utilization threshold and maximum size in GiB when expansion is enabled. The default maximum allows one 20% growth step rounded up to 8 GiB."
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

variable "password" {
  description = "Password for the RabbitMQ admin user. It is stored in Terraform state."
  type        = string
  sensitive   = true
  nullable    = false

  validation {
    # The provider measures the UTF-8 byte length. Unpadded base64 is ASCII.
    condition = (
      length(var.password) >= 8 &&
      floor(length(trim(base64encode(var.password), "=")) * 3 / 4) <= 32 &&
      length(regexall("[-|\\[\\]'`\"\\\\;]", var.password)) == 0
    )
    error_message = "password must have at least 8 characters and at most 32 UTF-8 bytes. Hyphen, vertical bar, square brackets, single quote, double quote, backtick, semicolon, and backslash are forbidden."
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
  description = "Additional RabbitMQ options passed to the provider with their original keys and string values."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for value in values(var.options) : value != null])
    error_message = "options values must be non-null strings."
  }
}

variable "load_balancers" {
  description = "Reserved internal and external PaaS load balancer settings."
  type = object({
    internal = optional(object({ dns_name = optional(string) }))
    external = optional(object({ dns_name = optional(string) }))
  })
  default = null

  validation {
    condition     = try(var.load_balancers.internal, null) == null
    error_message = "load_balancers.internal requires PaaS internal load balancer support in the RockitCloud provider."
  }

  validation {
    condition     = try(var.load_balancers.external, null) == null
    error_message = "load_balancers.external requires PaaS external load balancer support in the RockitCloud provider."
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
