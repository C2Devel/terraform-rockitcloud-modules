locals {
  high_availability   = var.topology != "standalone"
  arbitrator_required = var.topology == "arbitrator"
  interface_count     = length(var.network_interface_ids)
  cluster_node_count  = coalesce(var.node_count, local.interface_count > 0 ? local.interface_count : 3)
  instance_qty        = var.topology == "cluster" ? local.cluster_node_count : null
  vm_count            = coalesce(local.instance_qty, local.arbitrator_required ? 3 : 1)

  # Only the presence of the password affects Kibana's default access mode.
  password_configured = nonsensitive(var.password != null)
  kibana_enabled      = var.kibana != null
  requested_anonymous = try(var.kibana.allow_anonymous, null)
  allow_anonymous = local.requested_anonymous != null ? local.requested_anonymous : (
    local.kibana_enabled && local.password_configured ? false : null
  )
  anonymous_role = local.requested_anonymous == true ? coalesce(var.kibana.anonymous_role, "viewer") : null
}
