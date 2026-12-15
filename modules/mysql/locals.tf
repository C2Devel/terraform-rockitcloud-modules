locals {
  # Preserve null, false and zero when adapting the provider nullable string types.
  provider_mysql_parameters = merge(var.mysql_parameters, {
    bin_log_enabled         = tostring(var.mysql_parameters.bin_log_enabled)
    gcs_fc_master_slave     = tostring(var.mysql_parameters.gcs_fc_master_slave)
    gcs_fc_single_primary   = tostring(var.mysql_parameters.gcs_fc_single_primary)
    innodb_buffer_pool_size = tostring(var.mysql_parameters.innodb_buffer_pool_size)
    innodb_io_capacity      = tostring(var.mysql_parameters.innodb_io_capacity)
    innodb_io_capacity_max  = tostring(var.mysql_parameters.innodb_io_capacity_max)
    innodb_log_file_size    = tostring(var.mysql_parameters.innodb_log_file_size)
    max_connect_errors      = tostring(var.mysql_parameters.max_connect_errors)
    max_heap_table_size     = tostring(var.mysql_parameters.max_heap_table_size)
    tmp_table_size          = tostring(var.mysql_parameters.tmp_table_size)
  })

  user_keys = keys(var.users)
  # Only map keys are declassified; passwords remain sensitive.
  password_keys = nonsensitive(keys(var.user_passwords))

  # Sort by SQL name. Keep the original key for password and grant lookups.
  sorted_user_names = sort([
    for key, user in var.users : jsonencode([user.name, key])
  ])
  sorted_database_names = sort([
    for key, database in var.databases : jsonencode([database.name, key])
  ])
  sorted_grant_names = {
    for key, database in var.databases : key => sort([
      for user_key in keys(database.users) : jsonencode([try(var.users[user_key].name, null), user_key])
    ])
  }

  # Iterate over the input keys so the block count is known even if names are not.
  ordered_user_keys = [
    for index, key in local.user_keys : jsondecode(local.sorted_user_names[index])[1]
  ]
  ordered_databases = [
    for index, key in keys(var.databases) : local.databases_with_ordered_grants[jsondecode(local.sorted_database_names[index])[1]]
  ]
  databases_with_ordered_grants = {
    for key, database in var.databases : key => merge(database, {
      ordered_grant_keys = [
        for index, user_key in keys(database.users) : jsondecode(local.sorted_grant_names[key][index])[1]
      ]
    })
  }

  galera_parameters = [
    "gcache_size", "gcs_fc_factor", "gcs_fc_limit", "gcs_fc_master_slave",
    "gcs_fc_single_primary", "pxc_strict_mode",
  ]
  engine_option_names = setunion(
    keys(var.mysql_parameters),
    [for name in keys(var.mysql_parameters) : join("", [
      for i, word in split("_", name) : i == 0 ? word : title(word)
    ])],
    ["vendor", "version", "tls", "tlsEnforce", "tls_enforce"]
  )
}
