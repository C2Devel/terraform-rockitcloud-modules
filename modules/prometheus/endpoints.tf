locals {
  # Keep the original service names and addresses for inventory.
  service_endpoints = tomap({
    for name, sets in {
      for ep in aws_paas_service.this.endpoints : ep.name => coalesce(ep.addresses, toset([]))...
      if ep.name != null
    } : name => setunion(sets...)
  })

  # Match component names once across both sources. Preserve address strings.
  vm_endpoints = flatten([
    for vm in aws_paas_service.this.instances : tolist(coalesce(vm.endpoints, toset([])))
  ])
  published_endpoints = concat(local.vm_endpoints, flatten([
    for name, addresses in local.service_endpoints : [
      for address in addresses : { name = name, address = address }
    ]
  ]))
  addresses_by_component = {
    for ep in local.published_endpoints : lower(trimspace(ep.name)) => ep.address...
    if ep.name != null && try(trimspace(ep.address) != "", false)
  }

  client_endpoints = {
    for component in ["prometheus", "alertmanager", "grafana"] :
    component => sort(distinct(lookup(local.addresses_by_component, component, [])))
  }
}
