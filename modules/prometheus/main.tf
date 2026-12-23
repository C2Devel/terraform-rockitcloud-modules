resource "aws_paas_service" "this" {
  name                         = var.name
  instance_type                = var.instance_type
  ssh_key_name                 = var.ssh_key_name
  subnet_ids                   = local.subnet_count > 0 ? var.subnet_ids : null
  network_interface_ids        = local.use_interfaces ? var.network_interface_ids : null
  security_group_ids           = var.security_group_ids
  high_availability            = false
  delete_interfaces_on_destroy = local.delete_interfaces_on_destroy

  root_volume {
    type = var.root_volume.type
    size = var.root_volume.size
    iops = var.root_volume.iops
  }

  data_volume {
    type = var.data_volume.type
    size = var.data_volume.size
    iops = var.data_volume.iops
  }

  dynamic "auto_disk_expansion" {
    for_each = var.auto_disk_expansion[*]
    content {
      enabled         = true
      condition_value = auto_disk_expansion.value.condition_value
      max_size_gb     = auto_disk_expansion.value.max_size_gb
    }
  }

  prometheus {
    class                 = "monitoring"
    remote_write_receiver = var.remote_write_receiver
  }

  lifecycle {
    precondition {
      condition     = local.subnet_count + local.interface_count == 1
      error_message = "Provide exactly one subnet ID or one network interface ID, never both."
    }

    precondition {
      condition     = length(local.selected_vpc_ids) == 1
      error_message = "The selected subnet or network interface and all security groups must belong to the same VPC."
    }

    precondition {
      condition     = var.vpc_id == null ? true : contains(local.selected_vpc_ids, var.vpc_id)
      error_message = "The selected network must belong to the specified vpc_id."
    }

    precondition {
      condition     = var.auto_disk_expansion == null ? true : var.auto_disk_expansion.max_size_gb > var.data_volume.size
      error_message = "auto_disk_expansion.max_size_gb must exceed data_volume.size."
    }

    # An attached ENI is expected after creation. Check its identity, not its availability.
    postcondition {
      condition     = !local.use_interfaces || toset(self.instances[*].interface_id) == toset(var.network_interface_ids)
      error_message = "K2 reported a different ENI from network_interface_ids. RockitCloud 26.3.0 only selects an ENI at service creation."
    }
  }
}
