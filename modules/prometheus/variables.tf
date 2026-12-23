variable "name" {
  description = "Unique technical name of the Prometheus service."
  type        = string
  nullable    = false

  validation {
    condition = (
      can(regex("^[a-z][a-z0-9.-]{1,18}[a-z0-9]$", var.name)) &&
      alltrue([for label in split(".", var.name) : label != "" && !startswith(label, "-") && !endswith(label, "-")])
    )
    error_message = "name must start with a letter and contain 3 to 20 lowercase Latin letters, digits, dots or hyphens. Dot-separated labels must be non-empty and cannot start or end with a hyphen."
  }
}

variable "vpc_id" {
  description = "Optional expected VPC ID for the subnet or ENI and all security groups."
  type        = string
  default     = null

  validation {
    condition     = var.vpc_id == null ? true : trimspace(var.vpc_id) != ""
    error_message = "vpc_id must be non-empty when supplied."
  }
}

variable "instance_type" {
  description = "K2 VM type available in the selected availability zone."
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
  description = "One existing subnet ID. Omit when using an existing network interface."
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
  description = "One existing ENI ID. The ENI must be free at creation. Omit when using a subnet."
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
    size = number
    iops = optional(number)
  })
  default  = { size = 32 }
  nullable = false

  validation {
    condition     = contains(["gp2", "io2"], var.root_volume.type)
    error_message = "root_volume.type must be gp2 or io2."
  }

  validation {
    condition     = try(var.root_volume.size > 0 && floor(var.root_volume.size) == var.root_volume.size, false)
    error_message = "root_volume.size must be a positive integer in GiB."
  }

  validation {
    condition = var.root_volume.type == "io2" ? try(
      var.root_volume.iops > 0 && floor(var.root_volume.iops) == var.root_volume.iops, false
    ) : var.root_volume.iops == null
    error_message = "Set root_volume.iops to a positive integer for io2 and omit it for gp2."
  }
}

variable "data_volume" {
  description = "Data volume type (default gp2), size in GiB, and io2 IOPS."
  type = object({
    type = optional(string, "gp2")
    size = number
    iops = optional(number)
  })
  nullable = false

  validation {
    condition     = contains(["gp2", "io2"], var.data_volume.type)
    error_message = "data_volume.type must be gp2 or io2."
  }

  validation {
    condition     = try(var.data_volume.size > 0 && floor(var.data_volume.size) == var.data_volume.size, false)
    error_message = "data_volume.size must be a positive integer in GiB."
  }

  validation {
    condition = var.data_volume.type == "io2" ? try(
      var.data_volume.iops > 0 && floor(var.data_volume.iops) == var.data_volume.iops, false
    ) : var.data_volume.iops == null
    error_message = "Set data_volume.iops to a positive integer for io2 and omit it for gp2."
  }
}

variable "auto_disk_expansion" {
  description = "Data disk growth limit in GiB and usage threshold in percent. Omit the object to disable automatic growth."
  type = object({
    max_size_gb     = number
    condition_value = number
    # Reject enabled = false explicitly instead of dropping it during type conversion.
    enabled = optional(bool, true)
  })
  default = null

  validation {
    condition     = var.auto_disk_expansion == null ? true : var.auto_disk_expansion.enabled
    error_message = "Set auto_disk_expansion to null to disable automatic growth."
  }

  validation {
    condition = var.auto_disk_expansion == null ? true : try(
      contains(range(70, 91), var.auto_disk_expansion.condition_value) &&
      var.auto_disk_expansion.max_size_gb > 0 && var.auto_disk_expansion.max_size_gb % 8 == 0,
      false
    )
    error_message = "auto_disk_expansion requires an integer condition_value from 70 to 90 and a positive max_size_gb in multiples of 8 GiB."
  }
}

variable "remote_write_receiver" {
  description = "Accept incoming Remote Write metrics. Requires K2 environment paas_v4_0 or later."
  type        = bool
  default     = false
  nullable    = false
}

variable "maintenance_window" {
  description = "Reserved weekly maintenance window. Only arbitrary maintenance time is supported."
  type = object({
    day_of_week = string
    hour        = number
  })
  default = null

  validation {
    condition     = var.maintenance_window == null
    error_message = "RockitCloud 26.3.0 cannot configure a maintenance window on aws_paas_service. Omit maintenance_window or set it to null."
  }
}

variable "tags" {
  description = "Reserved service tags, including Name. Only an empty map is supported."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) == 0
    error_message = "RockitCloud 26.3.0 cannot set tags on aws_paas_service. Omit tags or set it to {}."
  }
}
