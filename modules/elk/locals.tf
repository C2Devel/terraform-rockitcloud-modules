locals {
  high_availability   = var.topology != "standalone"
  arbitrator_required = var.topology == "arbitrator"
  is_cluster          = var.topology == "cluster"

  cluster_node_count = local.use_interfaces ? local.interface_count : coalesce(var.node_count, 3)
  instance_qty       = local.is_cluster ? local.cluster_node_count : null
  vm_count           = coalesce(local.instance_qty, local.arbitrator_required ? 3 : 1)

  password_configured = nonsensitive(var.password != null)
  allow_anonymous     = local.password_configured ? coalesce(var.allow_anonymous, false) : null
  anonymous_role      = var.allow_anonymous == true ? [coalesce(var.anonymous_role, "viewer")] : null

  # Compare normalized names only. Forward the original option keys unchanged.
  reserved_options = toset([
    "class", "serviceclass", "servicetype", "version", "engineversion", "password",
    "allowanonymous", "anonymousrole", "monitoring", "monitorby", "monitoringlabels",
    "options", "name", "topology", "nodecount", "highavailability", "arbitratorrequired",
    "arbitratorinstancetype", "instancetype", "instanceqty", "sshkeyname", "vpcid",
    "subnetids", "networkinterfaceids", "securitygroupids", "deleteinterfacesondestroy",
    "rootvolume", "rootvolumetype", "rootvolumesize", "rootvolumeiops",
    "datavolume", "datavolumetype", "datavolumesize", "datavolumeiops",
    "autodiskexpansion", "adesettings", "maintenance", "maintenancewindow", "tags",
    "loadbalancers", "internalbalancerrequired", "internalbalancername",
    "externalbalancerrequired", "externalbalancername", "backupsettings",
    "kibana", "logging", "logto", "loggingtags", "kibanaversion", "logstashversion",
  ])
  conflicting_options = [for key in keys(var.options) : key
    if contains(local.reserved_options, lower(replace(trimspace(key), "_", "")))
  ]
}
