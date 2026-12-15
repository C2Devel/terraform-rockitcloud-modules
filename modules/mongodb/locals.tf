locals {
  high_availability   = var.topology != "standalone"
  arbitrator_required = var.topology == "arbitrator"
  interface_count     = length(var.network_interface_ids)
  instance_qty        = var.topology == "replica_set" ? coalesce(var.node_count, local.interface_count > 0 ? local.interface_count : 3) : null
  vm_count            = coalesce(local.instance_qty, local.arbitrator_required ? 3 : 1)

  # Network lookups must wait for validation of the reserved inputs.
  reserved_settings_unset = (
    var.replica_set_name == null &&
    var.tls == null &&
    var.maintenance_window == null &&
    length(var.tags) == 0
  )

  selected_vpc_ids = toset(concat(
    data.aws_subnet.selected[*].vpc_id,
    data.aws_network_interface.selected[*].vpc_id,
    data.aws_security_group.selected[*].vpc_id,
  ))

  user_names     = sort(tolist(var.users))
  password_names = nonsensitive(keys(var.user_passwords))
  grant_users    = toset(flatten([for database in values(var.databases) : keys(try(database.grants, {}))]))

  # Reserve both the Terraform names and their corresponding K2 parameter names.
  dedicated_options = concat(
    [for key in keys(var.parameters) : replace(key, "_", "")],
    [
      "class", "serviceclass", "version", "engineversion",
      "topology", "highavailability", "arbitratorrequired", "instanceqty", "nodecount",
      "verbose", "storageenginecachesize", "replsetname", "replicasetname", "tls", "tlsenforce",
      "options", "monitoring", "monitorby", "monitoringlabels", "logging", "logto", "loggingtags",
      "backupsettings", "users", "databases", "maintenance", "maintenancewindow", "tags",
      "net.maxincomingconnections", "operationprofiling.mode", "operationprofiling.slowopthresholdms",
      "systemlog.quiet", "systemlog.verbosity", "storage.journal.commitintervalms",
      "storage.wiredtiger.engineconfig.cachesizegb", "replication.replsetname",
    ],
  )
  conflicting_options = [
    for key in keys(var.options) : key
    if contains(local.dedicated_options, lower(key)) || can(regex("(?i)^net[.](tls|ssl)([.]|$)", key))
  ]
}
