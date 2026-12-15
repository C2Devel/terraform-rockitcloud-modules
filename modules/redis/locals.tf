locals {
  topologies = {
    standalone = { instance_qty = null, cluster_type = null }
    sentinel_3 = { instance_qty = 3, cluster_type = "sentinel" }
    native_3   = { instance_qty = 3, cluster_type = "native" }
    native_6   = { instance_qty = 6, cluster_type = "native" }
  }
  topology          = local.topologies[var.topology]
  high_availability = local.topology.instance_qty != null
  interface_count   = coalesce(local.topology.instance_qty, 1)

  dedicated_redis_fields = concat(keys(var.parameters), [
    "class", "service_class", "version", "engine_version", "topology", "cluster_type",
    "high_availability", "instance_qty", "cluster_enabled", "password", "requirepass",
    "persistence_rdb", "persistence_aof", "appendonly", "maxmemory", "monitoring", "monitor_by", "monitoring_labels",
    "logging", "log_to", "logging_tags", "options",
  ])

  # Compare the camelCase option names with the module's snake_case fields.
  conflicting_options = setintersection(
    [for key in local.dedicated_redis_fields : replace(key, "_", "")],
    [for key in keys(var.options) : lower(key)],
  )
}
