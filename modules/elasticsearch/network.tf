# Counts depend on list lengths so individual IDs can be known after apply.
data "aws_subnet" "selected" {
  count = length(var.subnet_ids)
  id    = var.subnet_ids[count.index]
}

data "aws_network_interface" "selected" {
  count = length(var.network_interface_ids)
  id    = var.network_interface_ids[count.index]
}

data "aws_security_group" "selected" {
  count = length(var.security_group_ids)
  id    = var.security_group_ids[count.index]
}

locals {
  interface_zones = {
    for interface in data.aws_network_interface.selected : interface.availability_zone => interface.id...
  }
  interfaces_per_zone = [for interfaces in values(local.interface_zones) : length(interfaces)]

  selected_vpc_ids = toset(concat(
    data.aws_subnet.selected[*].vpc_id,
    data.aws_network_interface.selected[*].vpc_id,
    data.aws_security_group.selected[*].vpc_id,
  ))
}
