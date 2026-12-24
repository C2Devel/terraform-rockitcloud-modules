locals {
  high_availability   = var.topology != "single"
  arbitrator_required = var.topology == "arbitrator"
  instance_qty        = var.topology == "cluster" ? coalesce(var.node_count, 3) : null
  interface_count     = coalesce(local.instance_qty, local.arbitrator_required ? 3 : 1)

  # The provider's nullable integer attributes take decimal strings in bytes.
  memory_in_bytes = {
    for field, kib in {
      shared_buffers       = var.parameters.shared_buffers_kib
      effective_cache_size = var.parameters.effective_cache_size_kib
      work_mem             = var.parameters.work_mem_kib
      maintenance_work_mem = var.parameters.maintenance_work_mem_kib
    } : field => (kib == null ? null : tostring(kib * 1024))
  }

  dedicated_pgsql_fields = concat(
    keys(var.parameters),
    keys(local.memory_in_bytes),
    [
      "version", "engine_version", "replication_mode", "vendor", "tls", "tls_enforce",
      "pgbouncer", "pgbouncer_options", "default_pool_size", "max_client_conn", "pool_mode",
      "wal_keep_segments", "min_wal_size", "max_wal_size",
      "class", "monitoring", "monitor_by", "monitoring_labels", "logging", "log_to", "logging_tags",
    ],
  )

  user_names = toset(keys(var.users))
  # Reveal only map keys so Terraform can compare them without exposing passwords.
  password_names     = toset(nonsensitive(keys(var.user_passwords)))
  allowed_user_names = setunion(local.user_names, var.external_user_names)
  managed_user_names = {
    for key, user in aws_paas_pgsql_user.this : key => user.name
  }

  engine_major = try(tonumber(split(".", var.engine_version)[0]), 0)
}
