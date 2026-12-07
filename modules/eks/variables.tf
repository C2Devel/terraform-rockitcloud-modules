variable "create" {
  description = "Controls whether EKS resources are created."
  type        = bool
  default     = true
}

variable "name" {
  description = "Name of the EKS cluster. Matches terraform-aws-eks v21."
  type        = string
  default     = ""
}

variable "cluster_name" {
  description = "Deprecated compatibility alias for name."
  type        = string
  default     = null
}

variable "kubernetes_version" {
  description = "Kubernetes version for the EKS cluster. Matches terraform-aws-eks v21."
  type        = string
  default     = null
}

variable "cluster_version" {
  description = "Deprecated compatibility alias for kubernetes_version."
  type        = string
  default     = null
}

variable "vpc_id" {
  description = "ID of the VPC where security groups are created. Required when creating either the cluster or the node security group."
  type        = string
  default     = null
}

variable "subnet_ids" {
  description = "Subnet IDs used by the control plane and, by default, managed node groups. Non-HA control planes require exactly one subnet; HA control planes may use one or more subnets (multi-AZ when the region allows)."
  type        = list(string)
  default     = []
}

variable "control_plane_subnet_ids" {
  description = "Optional subnet IDs used only by the control plane. Same HA/non-HA subnet cardinality rules as subnet_ids."
  type        = list(string)
  default     = []
}

variable "additional_security_group_ids" {
  description = "Additional security group IDs attached to the cluster."
  type        = list(string)
  default     = null
}

variable "cluster_additional_security_group_ids" {
  description = "Deprecated v20 alias for additional_security_group_ids."
  type        = list(string)
  default     = null
}

variable "ip_family" {
  description = "IP family used by the cluster. RockitCloud currently supports only ipv4."
  type        = string
  default     = null

  validation {
    condition     = var.ip_family == null || var.ip_family == "ipv4"
    error_message = "RockitCloud EKS supports only ip_family = \"ipv4\"."
  }
}

variable "cluster_ip_family" {
  description = "Deprecated v20 alias for ip_family."
  type        = string
  default     = null

  validation {
    condition     = var.cluster_ip_family == null || var.cluster_ip_family == "ipv4"
    error_message = "RockitCloud EKS supports only cluster_ip_family = \"ipv4\"."
  }
}

variable "service_ipv4_cidr" {
  description = "Kubernetes service IPv4 CIDR. Must be private and between /12 and /24."
  type        = string
  default     = null
}

variable "cluster_service_ipv4_cidr" {
  description = "Deprecated compatibility alias for service_ipv4_cidr."
  type        = string
  default     = null
}

variable "pod_ipv4_cidr" {
  description = "K2 pod IPv4 CIDR."
  type        = string
  default     = null
}

variable "role_arn" {
  description = "Optional K2 cluster service role ARN passed to the EKS API."
  type        = string
  default     = null
}

variable "cluster_remote_access" {
  description = "K2 cluster control-plane remote access configuration."
  type = object({
    ec2_ssh_key = string
  })
  default = null
}

variable "tags" {
  description = "Tags applied to all resources."
  type        = map(string)
  default     = {}
}

variable "cluster_tags" {
  description = "Additional tags applied to the EKS cluster."
  type        = map(string)
  default     = {}
}

variable "create_security_group" {
  description = "Whether to create a security group for the cluster. Set false and pass security_group_id to reuse an existing group; additional rules can still be attached through security_group_additional_rules."
  type        = bool
  default     = null
}

variable "create_cluster_security_group" {
  description = "Deprecated v20 alias for create_security_group."
  type        = bool
  default     = null
}

variable "security_group_id" {
  description = "Existing security group ID to attach when create_security_group is false. Required unless the module creates the cluster SG."
  type        = string
  default     = null
}

variable "cluster_security_group_id" {
  description = "Deprecated compatibility alias for security_group_id."
  type        = string
  default     = null
}

variable "security_group_name" {
  description = "Name or name prefix for the cluster security group."
  type        = string
  default     = null
}

variable "cluster_security_group_name" {
  description = "Deprecated v20 alias for security_group_name."
  type        = string
  default     = null
}

variable "security_group_use_name_prefix" {
  description = "Whether security_group_name is used as a prefix."
  type        = bool
  default     = null
}

variable "cluster_security_group_use_name_prefix" {
  description = "Deprecated v20 alias for security_group_use_name_prefix."
  type        = bool
  default     = null
}

variable "security_group_description" {
  description = "Description of the cluster security group."
  type        = string
  default     = null
}

variable "cluster_security_group_description" {
  description = "Deprecated v20 alias for security_group_description."
  type        = string
  default     = null
}

variable "security_group_tags" {
  description = "Additional tags for the cluster security group."
  type        = map(string)
  default     = null
}

variable "cluster_security_group_tags" {
  description = "Deprecated v20 alias for security_group_tags."
  type        = map(string)
  default     = null
}

variable "cluster_api_port" {
  description = "Kubernetes API port exposed by the K2 kubeconfig endpoint."
  type        = number
  default     = 6443

  validation {
    condition     = var.cluster_api_port >= 1 && var.cluster_api_port <= 65535
    error_message = "cluster_api_port must be between 1 and 65535."
  }
}

variable "cluster_api_access_cidrs" {
  description = "Source CIDRs allowed to reach the K2 Kubernetes API through the cluster security group. An empty list is rejected."
  type        = list(string)
  default     = null

  validation {
    condition     = var.cluster_api_access_cidrs == null || length(var.cluster_api_access_cidrs) > 0
    error_message = "cluster_api_access_cidrs must contain at least one CIDR."
  }
}

variable "security_group_additional_rules" {
  description = "Additional rules for the cluster security group."
  type = map(object({
    protocol                   = optional(string, "tcp")
    from_port                  = number
    to_port                    = number
    type                       = optional(string, "ingress")
    description                = optional(string)
    cidr_blocks                = optional(list(string))
    ipv6_cidr_blocks           = optional(list(string))
    self                       = optional(bool, false)
    source_node_security_group = optional(bool, false)
    source_security_group_id   = optional(string)
  }))
  default = null
}

variable "cluster_security_group_additional_rules" {
  description = "Deprecated v20 alias for security_group_additional_rules."
  type = map(object({
    protocol                   = optional(string, "tcp")
    from_port                  = number
    to_port                    = number
    type                       = optional(string, "ingress")
    description                = optional(string)
    cidr_blocks                = optional(list(string))
    ipv6_cidr_blocks           = optional(list(string))
    self                       = optional(bool, false)
    source_node_security_group = optional(bool, false)
    source_security_group_id   = optional(string)
  }))
  default = null
}

variable "timeouts" {
  description = "Create, update, and delete timeout configuration for the cluster."
  type = object({
    create = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null
}

variable "cluster_timeouts" {
  description = "Deprecated v20 alias for timeouts."
  type = object({
    create = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null
}

variable "create_node_security_group" {
  description = "Whether to create a shared node security group. K2 attaches it through cluster vpc_config. Set false and pass node_security_group_id to reuse an existing group."
  type        = bool
  default     = true
}

variable "node_security_group_id" {
  description = "Existing shared node security group ID used when create_node_security_group is false. Must differ from the supplied cluster security group ID. Additional rules can still be attached through node_security_group_additional_rules."
  type        = string
  default     = ""
}

variable "node_security_group_name" {
  description = "Name or name prefix for the node security group."
  type        = string
  default     = null
}

variable "node_security_group_use_name_prefix" {
  description = "Whether node_security_group_name is used as a prefix."
  type        = bool
  default     = false
}

variable "node_security_group_description" {
  description = "Description of the node security group."
  type        = string
  default     = "EKS node shared security group"
}

variable "node_security_group_enable_recommended_rules" {
  description = "Whether to create node self-ingress and unrestricted egress rules."
  type        = bool
  default     = true
}

variable "node_security_group_tags" {
  description = "Additional tags for the node security group."
  type        = map(string)
  default     = {}
}

variable "node_security_group_additional_rules" {
  description = "Additional rules for the node security group."
  type = map(object({
    protocol                      = optional(string, "tcp")
    from_port                     = number
    to_port                       = number
    type                          = optional(string, "ingress")
    description                   = optional(string)
    cidr_blocks                   = optional(list(string))
    ipv6_cidr_blocks              = optional(list(string))
    self                          = optional(bool, false)
    source_cluster_security_group = optional(bool, false)
    source_security_group_id      = optional(string)
  }))
  default = {}
}

variable "legacy_cluster_params" {
  description = "RockitCloud-specific control-plane and integrated service configuration. Optional as a whole; master_config is required when provided. Nested *_required flags (except cluster_autoscaler_required) are module-level: false omits the block because the provider always enables a present block. Omit the nested block entirely to leave that service disabled."
  type = object({
    cluster_autoscaler_config = optional(object({
      cluster_autoscaler_required = optional(bool, true)
      cluster_autoscaler_user     = optional(string)
    }))
    docker_registry_config = optional(object({
      docker_registry_required = optional(bool, true)
      volume_size              = number
      volume_type              = string
      volume_iops              = optional(number)
    }))
    ebs_provider_config = optional(object({
      ebs_provider_required = optional(bool, true)
      ebs_user              = string
    }))
    ingress_config = optional(object({
      ingress_required = optional(bool, true)
      instance_type    = string
      volume_size      = number
      volume_type      = string
      public_ip        = optional(string)
      volume_iops      = optional(number)
    }))
    master_config = object({
      high_availability = bool
      instance_type     = string
      volume_size       = number
      volume_type       = string
      public_ip         = optional(string)
      volume_iops       = optional(number)
    })
    nlb_provider_config = optional(object({
      nlb_provider_required = optional(bool, true)
      nlb_user              = string
    }))
    placement_config = optional(object({
      affinity = optional(string)
      host_id  = optional(string)
      tenancy  = optional(string, "default")
    }))
    user_data_config = optional(object({
      user_data              = string
      user_data_content_type = string
    }))
  })
  default = null

  validation {
    condition     = var.legacy_cluster_params == null ? true : var.legacy_cluster_params.master_config != null
    error_message = "legacy_cluster_params.master_config must be set when legacy_cluster_params is provided. Omit legacy_cluster_params entirely to use cloud defaults."
  }

  validation {
    condition = var.legacy_cluster_params == null || try(
      contains(["cloud-config", "x-shellscript"], var.legacy_cluster_params.user_data_config.user_data_content_type),
      true
    )
    error_message = "legacy_cluster_params.user_data_config.user_data_content_type must be cloud-config or x-shellscript."
  }

  validation {
    condition = var.legacy_cluster_params == null ? true : alltrue([
      for config in [var.legacy_cluster_params.ingress_config, var.legacy_cluster_params.docker_registry_config] :
      config == null ? true : contains(["gp2", "io2", "st2", "st3"], config.volume_type)
    ])
    error_message = "legacy_cluster_params ingress_config.volume_type and docker_registry_config.volume_type must be one of gp2, io2, st2, st3."
  }
}

variable "eks_managed_node_group_defaults" {
  description = "Shared node group defaults. Non-null per-group attributes override these with a shallow merge; nested maps and objects are replaced as a whole. The create flag is read only from each group."
  type        = any
  default     = {}
  nullable    = false
}

variable "eks_managed_node_groups" {
  description = "Map of K2 EKS managed node groups using the terraform-aws-eks input name."
  type = map(object({
    create             = optional(bool)
    name               = optional(string)
    kubernetes_version = optional(string)
    cluster_version    = optional(string)
    subnet_ids         = optional(list(string))
    min_size           = optional(number)
    max_size           = optional(number)
    desired_size       = optional(number)
    capacity_type      = optional(string)
    disk_size          = optional(number)
    instance_types     = optional(list(string))
    labels             = optional(map(string))
    taints = optional(map(object({
      key    = string
      value  = optional(string)
      effect = string
    })))
    update_config = optional(object({
      max_unavailable            = optional(number)
      max_unavailable_percentage = optional(number)
    }))
    remote_access = optional(object({
      ec2_ssh_key = string
      source_security_group_ids = optional(list(string), [])
    }))
    tags = optional(map(string))

    ami_id                 = optional(string)
    ami_type               = optional(string)
    force_update_version   = optional(bool)
    node_role_arn          = optional(string)
    release_version        = optional(string)
    create_launch_template = optional(bool)
    launch_template_id     = optional(string)
    launch_template_name   = optional(string)
  }))
  default = {}

  validation {
    condition = alltrue([
      for group in values(var.eks_managed_node_groups) :
      try(group.min_size >= 0, true) &&
      try(group.max_size >= 1, true) &&
      try(group.desired_size >= group.min_size, true) &&
      try(group.desired_size <= group.max_size, true)
    ])
    error_message = "Each managed node group must satisfy 0 <= min_size <= desired_size <= max_size and max_size >= 1."
  }

  validation {
    condition = alltrue([
      for group in values(var.eks_managed_node_groups) :
      group.instance_types == null || length(group.instance_types) > 0
    ])
    error_message = "Each managed node group instance_types list must contain at least one instance type."
  }

  validation {
    condition = alltrue(flatten([
      for group in values(var.eks_managed_node_groups) : [
        for key, value in coalesce(group.labels, {}) :
        length(split("/", key)) <= 2 &&
        length(element(reverse(split("/", key)), 0)) >= 1 &&
        length(element(reverse(split("/", key)), 0)) <= 63 &&
        length(value) >= 1 && length(value) <= 63
      ]
    ]))
    error_message = "Managed node group label names and values must each contain 1-63 characters; keys may include one Kubernetes DNS prefix."
  }

  validation {
    condition = alltrue([
      for group in values(var.eks_managed_node_groups) :
      group.capacity_type == null || group.capacity_type == "ON_DEMAND"
    ])
    error_message = "RockitCloud EKS supports only capacity_type = \"ON_DEMAND\"."
  }

  validation {
    condition = alltrue([
      for group in values(var.eks_managed_node_groups) :
      group.ami_id == null &&
      group.ami_type == null &&
      group.force_update_version == null &&
      group.node_role_arn == null &&
      group.release_version == null &&
      group.create_launch_template == null &&
      group.launch_template_id == null &&
      group.launch_template_name == null
    ])
    error_message = "RockitCloud managed node groups do not support IAM roles, custom AMIs, release versions, force updates, or launch templates."
  }

  validation {
    condition = alltrue([
      for group in values(var.eks_managed_node_groups) :
      try(length(group.remote_access.source_security_group_ids), 0) == 0
    ])
    error_message = "RockitCloud managed node groups do not support remote_access.source_security_group_ids: the K2 API rejects it. Allow SSH through node_security_group_additional_rules instead."
  }

  validation {
    condition = alltrue([
      for group in values(var.eks_managed_node_groups) :
      try(
        (group.update_config.max_unavailable == null) !=
        (group.update_config.max_unavailable_percentage == null),
        true
      )
    ])
    error_message = "Set exactly one of max_unavailable or max_unavailable_percentage in update_config."
  }
}

variable "enable_irsa" {
  description = "Unsupported AWS compatibility input. Must remain false."
  type        = bool
  default     = false

  validation {
    condition     = !var.enable_irsa
    error_message = "IRSA/OIDC is not supported by the RockitCloud provider."
  }
}

variable "addons" {
  description = "Unsupported AWS compatibility input. Must remain empty."
  type        = any
  default     = {}

  validation {
    condition     = var.addons == null || try(length(var.addons), 0) == 0
    error_message = "EKS managed addons are not supported by the RockitCloud provider."
  }
}

variable "fargate_profiles" {
  description = "Unsupported AWS compatibility input. Must remain empty."
  type        = any
  default     = {}

  validation {
    condition     = try(length(var.fargate_profiles), 0) == 0
    error_message = "Fargate profiles are not supported by the RockitCloud provider."
  }
}

variable "self_managed_node_groups" {
  description = "Unsupported AWS compatibility input. Must remain empty."
  type        = any
  default     = {}

  validation {
    condition     = try(length(var.self_managed_node_groups), 0) == 0
    error_message = "Self-managed node groups are not supported by this module."
  }
}

variable "access_entries" {
  description = "Unsupported AWS compatibility input. Must remain empty."
  type        = any
  default     = {}

  validation {
    condition     = try(length(var.access_entries), 0) == 0
    error_message = "EKS access entries are not supported by the RockitCloud provider."
  }
}

variable "enabled_log_types" {
  description = "Unsupported AWS compatibility input. Must remain empty."
  type        = list(string)
  default     = []

  validation {
    condition     = length(var.enabled_log_types) == 0
    error_message = "EKS control-plane CloudWatch logging is not supported by the RockitCloud provider."
  }
}

variable "create_kms_key" {
  description = "Unsupported AWS compatibility input. Must remain false."
  type        = bool
  default     = false

  validation {
    condition     = !var.create_kms_key
    error_message = "KMS key creation is not supported by the RockitCloud provider."
  }
}

variable "authentication_mode" {
  description = "Compatibility input. RockitCloud uses certificate kubeconfig authentication."
  type        = string
  default     = "CONFIG_MAP"

  validation {
    condition     = var.authentication_mode == "CONFIG_MAP"
    error_message = "RockitCloud does not support EKS API authentication modes; use CONFIG_MAP."
  }
}

variable "compute_config" {
  description = "Unsupported AWS compatibility input. Must remain null."
  type        = any
  default     = null

  validation {
    condition     = var.compute_config == null
    error_message = "EKS Auto Mode is not supported by the RockitCloud provider."
  }
}
