locals {
  cluster_name       = var.name != "" ? var.name : (var.cluster_name != null ? var.cluster_name : "")
  kubernetes_version = var.kubernetes_version != null ? var.kubernetes_version : (var.cluster_version != null ? var.cluster_version : "")
  service_ipv4_cidr  = var.service_ipv4_cidr != null ? var.service_ipv4_cidr : var.cluster_service_ipv4_cidr
  ip_family          = coalesce(var.ip_family, var.cluster_ip_family, "ipv4")

  control_plane_subnet_ids = length(var.control_plane_subnet_ids) > 0 ? var.control_plane_subnet_ids : var.subnet_ids

  # Provider default is HA when master_config is omitted.
  high_availability = try(var.legacy_cluster_params.master_config.high_availability, true)

  additional_security_group_ids = coalesce(
    var.additional_security_group_ids,
    var.cluster_additional_security_group_ids,
    []
  )
  cluster_api_access_cidrs = coalesce(var.cluster_api_access_cidrs, [])

  create_security_group          = coalesce(var.create_security_group, var.create_cluster_security_group, true)
  security_group_name            = coalesce(var.security_group_name, var.cluster_security_group_name, "${local.cluster_name}-cluster")
  security_group_use_name_prefix = coalesce(var.security_group_use_name_prefix, var.cluster_security_group_use_name_prefix, false)
  security_group_description = coalesce(
    var.security_group_description,
    var.cluster_security_group_description,
    "EKS cluster security group"
  )
  security_group_additional_rules = coalesce(
    var.security_group_additional_rules,
    var.cluster_security_group_additional_rules,
    {}
  )
  security_group_tags = coalesce(var.security_group_tags, var.cluster_security_group_tags, {})
  timeouts            = var.timeouts != null ? var.timeouts : var.cluster_timeouts

  provided_cluster_security_group_id = var.security_group_id != null && var.security_group_id != "" ? var.security_group_id : (
    var.cluster_security_group_id != null ? var.cluster_security_group_id : ""
  )

  cluster_security_group_id = local.create_security_group && var.create ? try(aws_security_group.cluster[0].id, "") : local.provided_cluster_security_group_id
  node_security_group_id    = var.create_node_security_group && var.create ? try(aws_security_group.node[0].id, "") : var.node_security_group_id

  cluster_security_group_ids = compact(concat(
    [local.cluster_security_group_id],
    var.create_node_security_group || var.node_security_group_id != "" ? [local.node_security_group_id] : [],
    local.additional_security_group_ids
  ))

  node_security_group_name = coalesce(var.node_security_group_name, "${local.cluster_name}-node")

  security_group_additional_rule_maps = [
    for key, rule in local.security_group_additional_rules : {
      for index, cidr in(
        !(rule.self || rule.source_node_security_group || rule.source_security_group_id != null) &&
        length(rule.cidr_blocks == null ? [] : rule.cidr_blocks) > 1
        ? distinct(rule.cidr_blocks) : [""]
      ) :
      (index == 0 ? key : "${key}:${cidr}") => cidr == "" ? rule : merge(rule, {
        cidr_blocks      = [cidr]
        ipv6_cidr_blocks = index == 0 ? rule.ipv6_cidr_blocks : null
      })
    }
  ]
  security_group_additional_rule_instances = merge(local.security_group_additional_rule_maps...)

  node_security_group_additional_rule_maps = [
    for key, rule in var.node_security_group_additional_rules : {
      for index, cidr in(
        !(rule.self || rule.source_cluster_security_group || rule.source_security_group_id != null) &&
        length(rule.cidr_blocks == null ? [] : rule.cidr_blocks) > 1
        ? distinct(rule.cidr_blocks) : [""]
      ) :
      (index == 0 ? key : "${key}:${cidr}") => cidr == "" ? rule : merge(rule, {
        cidr_blocks      = [cidr]
        ipv6_cidr_blocks = index == 0 ? rule.ipv6_cidr_blocks : null
      })
    }
  ]
  node_security_group_additional_rule_instances = merge(local.node_security_group_additional_rule_maps...)

  # merge() silently overwrites duplicate keys. Detect user-supplied keys
  # that collide with generated <rule>:<cidr> keys before any rules are lost.
  additional_rule_keys_unique = alltrue([
    length(flatten([for rules in local.security_group_additional_rule_maps : keys(rules)])) == length(local.security_group_additional_rule_instances),
    length(flatten([for rules in local.node_security_group_additional_rule_maps : keys(rules)])) == length(local.node_security_group_additional_rule_instances),
  ])

  compatibility_alias_conflicts = compact([
    var.name != "" && var.cluster_name != null && var.name != var.cluster_name ? "name/cluster_name" : "",
    var.kubernetes_version != null && var.cluster_version != null && var.kubernetes_version != var.cluster_version ? "kubernetes_version/cluster_version" : "",
    var.service_ipv4_cidr != null && var.cluster_service_ipv4_cidr != null && var.service_ipv4_cidr != var.cluster_service_ipv4_cidr ? "service_ipv4_cidr/cluster_service_ipv4_cidr" : "",
    var.ip_family != null && var.cluster_ip_family != null && var.ip_family != var.cluster_ip_family ? "ip_family/cluster_ip_family" : "",
    var.additional_security_group_ids != null && var.cluster_additional_security_group_ids != null && var.additional_security_group_ids != var.cluster_additional_security_group_ids ? "additional_security_group_ids/cluster_additional_security_group_ids" : "",
    var.create_security_group != null && var.create_cluster_security_group != null && var.create_security_group != var.create_cluster_security_group ? "create_security_group/create_cluster_security_group" : "",
    var.security_group_id != null && var.cluster_security_group_id != null && var.security_group_id != var.cluster_security_group_id ? "security_group_id/cluster_security_group_id" : "",
    var.security_group_name != null && var.cluster_security_group_name != null && var.security_group_name != var.cluster_security_group_name ? "security_group_name/cluster_security_group_name" : "",
    var.security_group_use_name_prefix != null && var.cluster_security_group_use_name_prefix != null && var.security_group_use_name_prefix != var.cluster_security_group_use_name_prefix ? "security_group_use_name_prefix/cluster_security_group_use_name_prefix" : "",
    var.security_group_description != null && var.cluster_security_group_description != null && var.security_group_description != var.cluster_security_group_description ? "security_group_description/cluster_security_group_description" : "",
    var.security_group_additional_rules != null && var.cluster_security_group_additional_rules != null && var.security_group_additional_rules != var.cluster_security_group_additional_rules ? "security_group_additional_rules/cluster_security_group_additional_rules" : "",
    var.security_group_tags != null && var.cluster_security_group_tags != null && var.security_group_tags != var.cluster_security_group_tags ? "security_group_tags/cluster_security_group_tags" : "",
    var.timeouts != null && var.cluster_timeouts != null && var.timeouts != var.cluster_timeouts ? "timeouts/cluster_timeouts" : "",
  ])

  node_group_inputs = {
    for key, group in var.eks_managed_node_groups :
    key => merge(
      { for attribute, value in var.eks_managed_node_group_defaults : attribute => value if value != null },
      { for attribute, value in group : attribute => value if value != null }
    )
    if group.create == null || group.create
  }

  node_groups = {
    for key, group in local.node_group_inputs : key => merge(
      {
        name           = key
        subnet_ids     = var.subnet_ids
        instance_types = ["c5.large"]
        capacity_type  = "ON_DEMAND"
        disk_size      = 20
        min_size       = 1
        max_size       = 3
        labels         = {}
        tags           = {}
        remote_access  = null
      },
      group,
      {
        taints = {
          for name, taint in try(group.taints, {}) : name => merge({ value = null }, taint)
        }
        update_config = try(group.update_config, null) == null ? null : merge(
          { max_unavailable = null, max_unavailable_percentage = null },
          group.update_config
        )
      }
    )
  }

  node_group_desired_sizes = {
    for key, group in local.node_groups :
    key => coalesce(try(group.desired_size, null), max(group.min_size, 1))
  }

  cluster_autoscaler_enabled = try(
    var.legacy_cluster_params.cluster_autoscaler_config.cluster_autoscaler_required,
    false
  )

  node_group_errors = {
    for key, group in local.node_groups : key => compact([
      length(group.subnet_ids) > 0 ? "" :
      "Managed node group ${key} requires at least one subnet ID.",

      length(group.instance_types) > 0 ? "" :
      "Managed node group ${key} requires at least one instance type.",

      group.capacity_type == "ON_DEMAND" ? "" :
      "Managed node group ${key} supports only ON_DEMAND capacity.",

      (
        group.min_size >= 0 &&
        group.max_size >= 1 &&
        local.node_group_desired_sizes[key] >= group.min_size &&
        local.node_group_desired_sizes[key] <= group.max_size
      ) ? "" :
      "Managed node group ${key} must satisfy 0 <= min_size <= desired_size <= max_size and max_size >= 1.",

      !(
        try(group.kubernetes_version, null) != null &&
        try(group.cluster_version, null) != null &&
        try(group.kubernetes_version, null) != try(group.cluster_version, null)
      ) ? "" :
      "Managed node group ${key} has conflicting kubernetes_version and cluster_version aliases.",

      alltrue([
        for label, value in group.labels :
        length(split("/", label)) <= 2 &&
        length(element(reverse(split("/", label)), 0)) >= 1 &&
        length(element(reverse(split("/", label)), 0)) <= 63 &&
        length(value) >= 1 && length(value) <= 63
      ]) ? "" :
      "Managed node group ${key} label names and values must each contain 1-63 characters; keys may include one Kubernetes DNS prefix.",

      # With provider 26.2.4, an invalid taint value can produce a successful
      # apply while the previous value remains on the node and in the next plan.
      # The provider already checks taint lengths and effect.
      alltrue([
        for taint in values(group.taints) :
        can(regex("^([a-z0-9]([-a-z0-9]*[a-z0-9])?(\\.[a-z0-9]([-a-z0-9]*[a-z0-9])?)*/)?[A-Za-z0-9]([-A-Za-z0-9_.]*[A-Za-z0-9])?$", taint.key)) &&
        can(regex("^([A-Za-z0-9]([-A-Za-z0-9_.]*[A-Za-z0-9])?)?$", taint.value == null ? "" : taint.value))
      ]) ? "" :
      "Managed node group ${key} taints must follow Kubernetes rules: the key is an optional DNS prefix with a slash plus a name, the value is empty or starts and ends with a letter or digit; both may contain only letters, digits, '-', '_' and '.'.",

      (
        try(group.ami_id, null) == null &&
        try(group.ami_type, null) == null &&
        try(group.force_update_version, null) == null &&
        try(group.node_role_arn, null) == null &&
        try(group.release_version, null) == null &&
        try(group.create_launch_template, null) == null &&
        try(group.launch_template_id, null) == null &&
        try(group.launch_template_name, null) == null
      ) ? "" :
      "Managed node group ${key} cannot use IAM roles, custom AMIs, release versions, force updates, or launch templates.",

      try(length(group.remote_access.source_security_group_ids), 0) == 0 ? "" :
      "Managed node group ${key} cannot use remote_access.source_security_group_ids: the K2 API rejects it. Allow SSH through node_security_group_additional_rules instead.",

      (
        try(group.update_config, null) == null ||
        (
          (try(group.update_config.max_unavailable, null) == null) !=
          (try(group.update_config.max_unavailable_percentage, null) == null)
        )
      ) ? "" :
      "Managed node group ${key} update_config must set exactly one unavailable limit.",
    ])
  }

  placement_config = try(var.legacy_cluster_params.placement_config, null)
  placement_config_is_default = local.placement_config == null ? true : (
    coalesce(local.placement_config.tenancy, "default") == "default" &&
    coalesce(local.placement_config.affinity, "default") == "default" &&
    (local.placement_config.host_id == null ? "" : local.placement_config.host_id) == ""
  )

  legacy_cluster_params = var.legacy_cluster_params == null ? null : {
    cluster_autoscaler_config = var.legacy_cluster_params.cluster_autoscaler_config
    docker_registry_config = (
      try(var.legacy_cluster_params.docker_registry_config.docker_registry_required, true) == false
    ) ? null : var.legacy_cluster_params.docker_registry_config
    ebs_provider_config = (
      try(var.legacy_cluster_params.ebs_provider_config.ebs_provider_required, true) == false
    ) ? null : var.legacy_cluster_params.ebs_provider_config
    ingress_config = (
      try(var.legacy_cluster_params.ingress_config.ingress_required, true) == false
    ) ? null : var.legacy_cluster_params.ingress_config
    master_config = var.legacy_cluster_params.master_config
    nlb_provider_config = (
      try(var.legacy_cluster_params.nlb_provider_config.nlb_provider_required, true) == false
    ) ? null : var.legacy_cluster_params.nlb_provider_config
    placement_config = local.placement_config_is_default ? null : var.legacy_cluster_params.placement_config
    user_data_config = var.legacy_cluster_params.user_data_config
  }

  cluster_discovery_tag_key = "kubernetes.io/cluster/${local.cluster_name}"

  common_tags = merge(
    {
      (local.cluster_discovery_tag_key) = "owned"
    },
    var.tags
  )

  security_group_common_tags = {
    for key, value in local.common_tags : key => value
    if key != local.cluster_discovery_tag_key
  }
}
