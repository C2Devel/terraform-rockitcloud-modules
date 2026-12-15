locals {
  dedicated              = var.topology == "dedicated"
  coordinator_count      = local.dedicated ? 3 : 0
  interface_count        = length(var.network_interface_ids)
  subnet_default_brokers = local.dedicated ? 3 : 1
  broker_count = coalesce(
    var.broker_count,
    local.interface_count > 0 ? local.interface_count - local.coordinator_count : local.subnet_default_brokers,
  )
  instance_count    = local.broker_count + local.coordinator_count
  high_availability = local.dedicated || local.broker_count > 1

  expansion_max_size_gb = coalesce(
    var.auto_disk_expansion_settings.max_size_gb,
    try(ceil(var.data_volume.size * 1.2 / 8) * 8, 0),
  )

  supported_volume_types = ["gp2", "io2"]

  data_volumes = merge(
    { data_volume = var.data_volume },
    var.coordinator == null ? {} : { "coordinator.data_volume" = var.coordinator.data_volume },
  )
  root_volumes = merge(
    { root_volume = var.root_volume },
    var.coordinator == null ? {} : { "coordinator.root_volume" = var.coordinator.root_volume },
  )

  invalid_data_volumes = [
    for path, volume in local.data_volumes : path if !try(
      contains(local.supported_volume_types, volume.type) && volume.size >= 8 && volume.size % 8 == 0,
      false,
    )
  ]
  invalid_root_volumes = [
    for path, volume in local.root_volumes : path if !try(
      contains(local.supported_volume_types, volume.type) && volume.size > 0 && volume.size == floor(volume.size),
      false,
    )
  ]
  invalid_iops_volumes = [
    for path, volume in merge(local.data_volumes, local.root_volumes) : path
    if volume == null ? false : !try(
      volume.type == "io2" ? (
        volume.iops == floor(volume.iops) &&
        volume.iops >= 100 && volume.iops <= min(50000, 50 * volume.size)
      ) : volume.iops == null,
      false,
    )
  ]
}
