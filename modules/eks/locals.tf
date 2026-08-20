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
  endpoint_public_access_cidrs = coalesce(
    var.endpoint_public_access_cidrs,
    var.cluster_endpoint_public_access_cidrs,
    []
  )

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

  compatibility_alias_conflicts = compact([
    var.name != "" && var.cluster_name != null && var.name != var.cluster_name ? "name/cluster_name" : "",
    var.kubernetes_version != null && var.cluster_version != null && var.kubernetes_version != var.cluster_version ? "kubernetes_version/cluster_version" : "",
    var.service_ipv4_cidr != null && var.cluster_service_ipv4_cidr != null && var.service_ipv4_cidr != var.cluster_service_ipv4_cidr ? "service_ipv4_cidr/cluster_service_ipv4_cidr" : "",
    var.ip_family != null && var.cluster_ip_family != null && var.ip_family != var.cluster_ip_family ? "ip_family/cluster_ip_family" : "",
    var.additional_security_group_ids != null && var.cluster_additional_security_group_ids != null && var.additional_security_group_ids != var.cluster_additional_security_group_ids ? "additional_security_group_ids/cluster_additional_security_group_ids" : "",
    var.endpoint_public_access_cidrs != null && var.cluster_endpoint_public_access_cidrs != null && var.endpoint_public_access_cidrs != var.cluster_endpoint_public_access_cidrs ? "endpoint_public_access_cidrs/cluster_endpoint_public_access_cidrs" : "",
    var.create_security_group != null && var.create_cluster_security_group != null && var.create_security_group != var.create_cluster_security_group ? "create_security_group/create_cluster_security_group" : "",
    var.security_group_id != null && var.cluster_security_group_id != null && var.security_group_id != var.cluster_security_group_id ? "security_group_id/cluster_security_group_id" : "",
    var.security_group_name != null && var.cluster_security_group_name != null && var.security_group_name != var.cluster_security_group_name ? "security_group_name/cluster_security_group_name" : "",
    var.security_group_use_name_prefix != null && var.cluster_security_group_use_name_prefix != null && var.security_group_use_name_prefix != var.cluster_security_group_use_name_prefix ? "security_group_use_name_prefix/cluster_security_group_use_name_prefix" : "",
    var.security_group_description != null && var.cluster_security_group_description != null && var.security_group_description != var.cluster_security_group_description ? "security_group_description/cluster_security_group_description" : "",
    var.security_group_additional_rules != null && var.cluster_security_group_additional_rules != null && var.security_group_additional_rules != var.cluster_security_group_additional_rules ? "security_group_additional_rules/cluster_security_group_additional_rules" : "",
    var.security_group_tags != null && var.cluster_security_group_tags != null && var.security_group_tags != var.cluster_security_group_tags ? "security_group_tags/cluster_security_group_tags" : "",
    var.timeouts != null && var.cluster_timeouts != null && var.timeouts != var.cluster_timeouts ? "timeouts/cluster_timeouts" : "",
  ])

  node_groups = {
    for key, group in var.eks_managed_node_groups :
    key => merge(
      var.eks_managed_node_group_defaults,
      { for attribute, value in group : attribute => value if value != null }
    )
    if group.create == null || group.create
  }

  # Presence of these nested blocks enables the matching K2 integrated
  # service. The provider hardcodes *_required = true, so the module omits
  # the block when the caller sets the flag to false.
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
    placement_config = var.legacy_cluster_params.placement_config
    user_data_config = var.legacy_cluster_params.user_data_config
  }

  common_tags = merge(
    {
      "kubernetes.io/cluster/${local.cluster_name}" = "owned"
    },
    var.tags
  )
}
