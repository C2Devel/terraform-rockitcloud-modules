locals {
  # Preserve the published names and values for inventory and diagnostics.
  service_endpoints = tomap({
    for name, sets in {
      for ep in aws_paas_service.this.endpoints : ep.name => coalesce(ep.addresses, toset([]))...
      if ep.name != null
    } : name => setunion(sets...)
  })

  vm_endpoints = flatten([
    for vm in aws_paas_service.this.instances : tolist(coalesce(vm.endpoints, toset([])))
  ])
  published_addresses = concat(local.vm_endpoints, flatten([
    for name, addresses in local.service_endpoints : [
      for address in addresses : { name = name, address = address }
    ]
  ]))

  arbitrators = [
    for vm in aws_paas_service.this.instances : vm
    if contains(["arbitrator", "arbiter"], lower(trimspace(coalesce(vm.role, "unknown"))))
  ]
  arbitrator_addresses = compact(flatten([
    for vm in local.arbitrators : [vm.name, vm.private_ip, coalesce(vm.endpoints, toset([]))[*].address]
  ]))
  host_pattern = "^(?:[[:alpha:]][[:alnum:]+.-]*://)?(\\[[0-9A-Fa-f:.]+\\]|[^:/?#[:space:]]+)(?::[0-9]+)?(?:[/?#].*)?$"
  hosts = {
    for address in toset(compact(concat(local.arbitrator_addresses, local.published_addresses[*].address))) :
    address => try(trimsuffix(lower(regex(local.host_pattern, trimspace(address))[0]), "."), "")
  }
  arbitrator_hosts = toset([for address in local.arbitrator_addresses : local.hosts[address]])

  addresses_by_component = {
    for ep in local.published_addresses : lower(trimspace(ep.name)) => ep.address...
    if ep.name != null && try(local.hosts[ep.address] != "" && !contains(local.arbitrator_hosts, local.hosts[ep.address]), false)
  }
  client_addresses = {
    for component in ["elasticsearch", "logstash", "kibana"] :
    component => sort(distinct(try(local.addresses_by_component[component], [])))
  }

  standalone_ip = try(trimspace(one(aws_paas_service.this.instances).private_ip), "")
  beats_addresses = length(local.client_addresses.logstash) > 0 ? local.client_addresses.logstash : (
    var.topology == "standalone" && local.standalone_ip != "" && length(local.arbitrators) == 0
    ? ["${local.standalone_ip}:5044"] : []
  )
}
