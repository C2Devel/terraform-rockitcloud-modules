locals {
  subnet_count      = length(var.subnet_ids)
  interface_count   = length(var.network_interface_ids)
  use_existing_enis = local.interface_count > 0
  node_count        = coalesce(var.node_count, local.use_existing_enis ? local.interface_count : 1)
  high_availability = local.node_count > 1

  monitoring_enabled = var.monitoring == "enabled"
  logging_enabled    = var.logging == "enabled"

  # K2 grows the disk by 20% and rounds the result up to a multiple of 8 GiB.
  expansion = {
    condition_value = var.auto_disk_expansion_settings.condition_value
    max_size_gb = coalesce(
      var.auto_disk_expansion_settings.max_size_gb,
      ceil(var.data_volume.size * 1.2 / 8) * 8,
    )
  }
}
