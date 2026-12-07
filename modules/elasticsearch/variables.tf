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
  description = "Elasticsearch engine version available in the selected K2 region."
  type        = string
  nullable    = false

  validation {
    condition     = trimspace(var.engine_version) != ""
    error_message = "engine_version must be non-empty."
  }
}

variable "topology" {
  description = "Service topology: standalone, arbitrator, or cluster."
  type        = string
  default     = "standalone"
  nullable    = false

  validation {
    condition     = contains(["standalone", "arbitrator", "cluster"], var.topology)
    error_message = "topology must be standalone, arbitrator, or cluster."
  }
}

variable "node_count" {
  description = "Number of data nodes for cluster. Defaults to the number of supplied ENIs or to three with subnet placement."
  type        = number
  default     = null

  validation {
    condition     = var.node_count == null ? true : contains(range(3, 10), var.node_count)
    error_message = "node_count must be an integer from 3 to 9."
  }
}

variable "instance_type" {
  description = "K2 instance type for Elasticsearch data nodes."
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
      trimspace(var.root_volume.type) != "" && var.root_volume.size > 0 && floor(var.root_volume.size) == var.root_volume.size &&
      (var.root_volume.iops == null ? var.root_volume.type != "io2" : (
        var.root_volume.type == "io2" && var.root_volume.iops > 0 && floor(var.root_volume.iops) == var.root_volume.iops
      ))
    )
    error_message = "root_volume requires a non-empty type and a positive integer size in GiB. Set positive integer IOPS for io2 only."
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
      trimspace(var.data_volume.type) != "" && var.data_volume.size > 0 && floor(var.data_volume.size) == var.data_volume.size &&
      (var.data_volume.iops == null ? var.data_volume.type != "io2" : (
        var.data_volume.type == "io2" && var.data_volume.iops > 0 && floor(var.data_volume.iops) == var.data_volume.iops
      )),
      false,
    )
    error_message = "data_volume requires a non-empty type and a positive integer size in GiB. Set positive integer IOPS for io2 only."
  }
}

variable "auto_disk_expansion" {
  description = "Automatic data volume expansion settings. Set condition_value as a percentage and max_size_gb in GiB. Omit the object to disable expansion."
  type = object({
    enabled         = optional(bool, true)
    condition_value = number
    max_size_gb     = number
  })
  default = null

  # Terraform drops undeclared object attributes during type conversion.
  validation {
    condition     = var.auto_disk_expansion == null ? true : var.auto_disk_expansion.enabled
    error_message = "Set auto_disk_expansion to null to disable automatic disk growth."
  }

  validation {
    condition = var.auto_disk_expansion == null ? true : try(
      contains(range(70, 91), var.auto_disk_expansion.condition_value) &&
      var.auto_disk_expansion.max_size_gb > 0 && var.auto_disk_expansion.max_size_gb % 8 == 0,
      false,
    )
    error_message = "auto_disk_expansion requires an integer threshold from 70 to 90 and a positive maximum in multiples of 8 GiB."
  }
}

variable "password" {
  description = "Optional Elasticsearch password. It is stored in Terraform state."
  type        = string
  default     = null
  sensitive   = true

  validation {
    condition = var.password == null ? true : (
      length(var.password) >= 8 && length(var.password) <= 128 &&
      length(regexall("[-^!:;%'`\"\\\\]", var.password)) == 0
    )
    error_message = "password must be 8 to 128 characters and cannot contain hyphen, caret, exclamation mark, colon, semicolon, percent, single quote, double quote, backtick, or backslash."
  }
}

variable "kibana" {
  description = "Enable Kibana with an optional anonymous access mode and viewer or editor role. Omit the object to disable Kibana."
  type = object({
    allow_anonymous = optional(bool)
    anonymous_role  = optional(string)
  })
  default = null

  validation {
    condition     = try(var.kibana.anonymous_role, null) == null ? true : contains(["viewer", "editor"], var.kibana.anonymous_role)
    error_message = "kibana.anonymous_role must be viewer or editor."
  }

  validation {
    condition     = try(var.kibana.anonymous_role, null) == null || try(var.kibana.allow_anonymous, null) == true
    error_message = "Set kibana.anonymous_role only with kibana.allow_anonymous = true."
  }
}

variable "options" {
  description = "Additional Elasticsearch options passed to the provider with their original keys and string values."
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

variable "arbitrator_instance_type" {
  description = "Reserved instance type for the arbitrator VM."
  type        = string
  default     = null

  validation {
    condition     = var.arbitrator_instance_type == null
    error_message = "arbitrator_instance_type requires support for selecting an independent arbitrator instance type in the RockitCloud provider."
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
