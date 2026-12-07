mock_provider "aws" {
  mock_data "aws_subnet" {
    defaults = {
      vpc_id            = "vpc-test"
      availability_zone = "zone-a"
    }
  }

  mock_data "aws_network_interface" {
    defaults = { vpc_id = "vpc-test" }
  }

  mock_data "aws_security_group" {
    defaults = { vpc_id = "vpc-test" }
  }
}

variables {
  name               = "test-mongodb"
  engine_version     = "7.0"
  instance_type      = "c5.large"
  subnet_ids         = ["subnet-a"]
  security_group_ids = ["sg-test"]
  data_volume        = { type = "gp2", size = 64 }
}

run "invalid_service_name" {
  command = plan

  variables {
    name = "Upper-Name"
  }

  expect_failures = [var.name]
}

run "empty_engine_version" {
  command = plan

  variables {
    engine_version = " "
  }

  expect_failures = [var.engine_version]
}

run "invalid_topology" {
  command = plan

  variables {
    topology = "cluster"
  }

  expect_failures = [var.topology]
}

run "fractional_node_count" {
  command = plan

  variables {
    topology   = "replica_set"
    node_count = 3.5
  }

  expect_failures = [var.node_count]
}

run "node_count_above_maximum" {
  command = plan

  variables {
    topology   = "replica_set"
    node_count = 7
  }

  expect_failures = [var.node_count]
}

run "fixed_topology_with_node_count" {
  command = plan

  variables {
    topology   = "arbitrator"
    node_count = 3
  }

  expect_failures = [aws_paas_service.this]
}

run "missing_placement" {
  command = plan

  variables {
    subnet_ids = []
  }

  expect_failures = [aws_paas_service.this]
}

run "both_placement_methods" {
  command = plan

  variables {
    network_interface_ids = ["eni-a"]
  }

  expect_failures = [aws_paas_service.this]
}

run "duplicate_subnet" {
  command = plan

  variables {
    topology   = "replica_set"
    subnet_ids = ["subnet-a", "subnet-b", "subnet-a"]
  }

  expect_failures = [var.subnet_ids]
}

run "duplicate_eni" {
  command = plan

  variables {
    topology              = "arbitrator"
    subnet_ids            = []
    network_interface_ids = ["eni-a", "eni-a", "eni-c"]
  }

  expect_failures = [var.network_interface_ids]
}

run "no_security_groups" {
  command = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "standalone_with_multiple_subnets" {
  command = plan

  variables {
    subnet_ids = ["subnet-a", "subnet-b", "subnet-c"]
  }

  expect_failures = [aws_paas_service.this]
}

run "ha_with_two_subnets" {
  command = plan

  variables {
    topology   = "replica_set"
    subnet_ids = ["subnet-a", "subnet-b"]
  }

  expect_failures = [aws_paas_service.this]
}

run "ha_with_duplicate_subnet_zones" {
  command = plan

  variables {
    topology   = "replica_set"
    subnet_ids = ["subnet-a", "subnet-b", "subnet-c"]
  }

  expect_failures = [aws_paas_service.this]
}

run "replica_set_with_two_interfaces" {
  command = plan

  variables {
    topology              = "replica_set"
    subnet_ids            = []
    network_interface_ids = ["eni-a", "eni-b"]
  }

  expect_failures = [aws_paas_service.this]
}

run "replica_set_interface_count_mismatch" {
  command = plan

  variables {
    topology              = "replica_set"
    node_count            = 4
    subnet_ids            = []
    network_interface_ids = ["eni-a", "eni-b", "eni-c"]
  }

  expect_failures = [aws_paas_service.this]
}

run "arbitrator_missing_interface" {
  command = plan

  variables {
    topology              = "arbitrator"
    subnet_ids            = []
    network_interface_ids = ["eni-a", "eni-b"]
  }

  expect_failures = [aws_paas_service.this]
}

run "mixed_vpcs" {
  command = plan

  override_data {
    target = data.aws_security_group.selected[0]
    values = { vpc_id = "vpc-other" }
  }

  expect_failures = [aws_paas_service.this]
}

run "io2_without_iops" {
  command = plan

  variables {
    data_volume = { type = "io2", size = 64 }
  }

  expect_failures = [var.data_volume]
}

run "iops_on_gp2" {
  command = plan

  variables {
    data_volume = { type = "gp2", size = 64, iops = 1 }
  }

  expect_failures = [var.data_volume]
}

run "fractional_root_size" {
  command = plan

  variables {
    root_volume = { size = 32.5 }
  }

  expect_failures = [var.root_volume]
}

run "unaligned_root_size" {
  command = plan

  variables {
    root_volume = { size = 33 }
  }

  expect_failures = [var.root_volume]
}

run "unaligned_data_size" {
  command = plan

  variables {
    data_volume = { type = "gp2", size = 65 }
  }

  expect_failures = [var.data_volume]
}

run "root_io2_below_minimum_iops" {
  command = plan

  variables {
    root_volume = { type = "io2", size = 32, iops = 99 }
  }

  expect_failures = [var.root_volume]
}

run "data_io2_above_size_based_iops_limit" {
  command = plan

  variables {
    data_volume = { type = "io2", size = 64, iops = 3201 }
  }

  expect_failures = [var.data_volume]
}

run "data_io2_above_absolute_iops_limit" {
  command = plan

  variables {
    data_volume = { type = "io2", size = 1024, iops = 50001 }
  }

  expect_failures = [var.data_volume]
}

run "io2_at_iops_limits" {
  command = plan

  variables {
    root_volume = { type = "io2", size = 32, iops = 100 }
    data_volume = { type = "io2", size = 1024, iops = 50000 }
  }

  assert {
    condition = (
      aws_paas_service.this.root_volume[0].iops == 100 &&
      aws_paas_service.this.data_volume[0].iops == 50000
    )
    error_message = "The io2 IOPS limits must be inclusive and valid values must reach the provider."
  }
}

run "expansion_threshold_out_of_range" {
  command = plan

  variables {
    auto_disk_expansion = { condition_value = 91, max_size_gb = 128 }
  }

  expect_failures = [var.auto_disk_expansion]
}

run "expansion_maximum_not_multiple_of_eight" {
  command = plan

  variables {
    auto_disk_expansion = { condition_value = 80, max_size_gb = 73 }
  }

  expect_failures = [var.auto_disk_expansion]
}

run "expansion_maximum_equals_disk_size" {
  command = plan

  variables {
    auto_disk_expansion = { condition_value = 80, max_size_gb = 64 }
  }

  expect_failures = [aws_paas_service.this]
}

run "maxconns_below_minimum" {
  command = plan

  variables {
    parameters = { maxconns = 9 }
  }

  expect_failures = [var.parameters]
}

run "invalid_profile" {
  command = plan

  variables {
    parameters = { profile = "slowop" }
  }

  expect_failures = [var.parameters]
}

run "negative_slowms" {
  command = plan

  variables {
    parameters = { slowms = -1 }
  }

  expect_failures = [var.parameters]
}

run "slowms_above_maximum" {
  command = plan

  variables {
    parameters = { slowms = 36000001 }
  }

  expect_failures = [var.parameters]
}

run "invalid_verbosity" {
  command = plan

  variables {
    parameters = { verbositylevel = "vvvvvv" }
  }

  expect_failures = [var.parameters]
}

run "fractional_journal_interval" {
  command = plan

  variables {
    parameters = { journal_commit_interval = 1.5 }
  }

  expect_failures = [var.parameters]
}

run "cache_below_minimum" {
  command = plan

  variables {
    parameters = { storage_engine_cache_size_gib = 0.24 }
  }

  expect_failures = [var.parameters]
}

run "cache_above_maximum" {
  command = plan

  variables {
    parameters = { storage_engine_cache_size_gib = 100000.01 }
  }

  expect_failures = [var.parameters]
}

run "dotted_option_conflicts_with_parameter" {
  command = plan

  variables {
    options = { "systemLog.quiet" = "true" }
  }

  expect_failures = [aws_paas_service.this]
}

run "dotted_option_rejects_empty_segment" {
  command = plan

  variables {
    options = { "operationProfiling..slowOpSampleRate" = "0.5" }
  }

  expect_failures = [var.options]
}

run "dotted_option_cannot_enable_tls" {
  command = plan

  variables {
    options = { "net.tls.mode" = "requireTLS" }
  }

  expect_failures = [aws_paas_service.this]
}

run "dotted_option_preserves_full_key" {
  command = plan

  variables {
    options = { "operationProfiling.slowOpSampleRate" = "0.5" }
  }

  assert {
    condition     = aws_paas_service.this.mongodb[0].options["operationProfiling.slowOpSampleRate"] == "0.5"
    error_message = "The MongoDB option must reach the provider with its dotted name and value intact."
  }
}

run "option_must_start_with_lowercase" {
  command = plan

  variables {
    options = { ExtraSetting = "example" }
  }

  expect_failures = [var.options]
}

run "option_conflicts_with_parameter" {
  command = plan

  variables {
    options = { storageEngineCacheSize = "1.5" }
  }

  expect_failures = [aws_paas_service.this]
}

run "option_cannot_enable_tls" {
  command = plan

  variables {
    options = { tlsEnforce = "true" }
  }

  expect_failures = [aws_paas_service.this]
}

run "backup_requires_bucket" {
  command = plan

  variables {
    backup_settings = { enabled = true, user_login = "backup@example.test", start_time = "02:30" }
  }

  expect_failures = [var.backup_settings]
}

run "backup_requires_login" {
  command = plan

  variables {
    backup_settings = { enabled = true, bucket_name = "backup", start_time = "02:30" }
  }

  expect_failures = [var.backup_settings]
}

run "backup_requires_start_time" {
  command = plan

  variables {
    backup_settings = { enabled = true, bucket_name = "backup", user_login = "backup@example.test" }
  }

  expect_failures = [var.backup_settings]
}

run "invalid_backup_start_time" {
  command = plan

  variables {
    backup_settings = { enabled = true, bucket_name = "backup", user_login = "backup@example.test", start_time = "24:00" }
  }

  expect_failures = [var.backup_settings]
}

run "invalid_backup_retention" {
  command = plan

  variables {
    backup_settings = { enabled = false, expiration_days = 3651 }
  }

  expect_failures = [var.backup_settings]
}

run "invalid_user_name" {
  command = plan

  variables {
    users = ["root"]
  }

  expect_failures = [var.users]
}

run "invalid_database_name" {
  command = plan

  variables {
    databases = { admin = {} }
  }

  expect_failures = [var.databases]
}

run "missing_password" {
  command = plan

  variables {
    users = ["reader"]
  }

  expect_failures = [aws_paas_service.this]
}

run "extra_password" {
  command = plan

  variables {
    user_passwords = { reader = "test-password" }
  }

  expect_failures = [aws_paas_service.this]
}

run "null_password" {
  command = plan

  variables {
    users          = ["reader"]
    user_passwords = { reader = null }
  }

  expect_failures = [var.user_passwords]
}

run "empty_password" {
  command = plan

  variables {
    users          = ["reader"]
    user_passwords = { reader = "" }
  }

  expect_failures = [var.user_passwords]
}

run "password_with_single_quote" {
  command = plan

  variables {
    users          = ["reader"]
    user_passwords = { reader = "test'password" }
  }

  expect_failures = [var.user_passwords]
}

run "password_with_double_quote" {
  command = plan

  variables {
    users          = ["reader"]
    user_passwords = { reader = "test\"password" }
  }

  expect_failures = [var.user_passwords]
}

run "password_with_backtick" {
  command = plan

  variables {
    users          = ["reader"]
    user_passwords = { reader = "test`password" }
  }

  expect_failures = [var.user_passwords]
}

run "password_with_backslash" {
  command = plan

  variables {
    users          = ["reader"]
    user_passwords = { reader = "test\\password" }
  }

  expect_failures = [var.user_passwords]
}

run "grant_for_unknown_user" {
  command = plan

  variables {
    databases = { app = { grants = { reader = ["read"] } } }
  }

  expect_failures = [aws_paas_service.this]
}

run "empty_grant" {
  command = plan

  variables {
    users          = ["reader"]
    user_passwords = { reader = "test-password" }
    databases      = { app = { grants = { reader = [] } } }
  }

  expect_failures = [var.databases]
}

run "invalid_role" {
  command = plan

  variables {
    users          = ["reader"]
    user_passwords = { reader = "test-password" }
    databases      = { app = { grants = { reader = ["root"] } } }
  }

  expect_failures = [var.databases]
}

run "unsupported_replica_set_name" {
  command = plan

  variables {
    topology         = "replica_set"
    replica_set_name = "orders-rs"
  }

  expect_failures = [var.replica_set_name]
}

run "unsupported_tls_even_when_disabled" {
  command = plan

  variables {
    tls = { enabled = false, enforce = false }
  }

  expect_failures = [var.tls]
}

run "unsupported_maintenance_window" {
  command = plan

  variables {
    maintenance_window = { day_of_week = "SUN", hour = 3 }
  }

  expect_failures = [var.maintenance_window]
}

run "unsupported_service_tags" {
  command = plan

  variables {
    tags = { Name = "Test MongoDB" }
  }

  expect_failures = [var.tags]
}


run "unsupported_root_volume_type" {
  command = plan

  variables {
    root_volume = { type = "gp3" }
  }

  expect_failures = [var.root_volume]
}

run "invalid_monitoring_label_key" {
  command = plan

  variables {
    monitoring = { monitor_by = "fm-cluster-prometheus", monitoring_labels = { "app.team" = "ops" } }
  }

  expect_failures = [var.monitoring]
}

run "non_ascii_monitoring_label_value" {
  command = plan

  variables {
    monitoring = { monitor_by = "fm-cluster-prometheus", monitoring_labels = { team = "é" } }
  }

  expect_failures = [var.monitoring]
}

run "unsupported_database_restore" {
  command = plan

  variables {
    databases = { orders = { backup_id = "backup-test", backup_db_name = "archived_orders" } }
  }

  expect_failures = [var.databases]
}

run "unsupported_database_restore_api_spelling" {
  command = plan

  variables {
    databases = { orders = { backupId = "backup-test", backupDbName = "archived_orders" } }
  }

  expect_failures = [var.databases]
}

run "null_database_definition" {
  command = plan

  variables {
    databases = { orders = null }
  }

  expect_failures = [var.databases]
}

run "duplicate_database_names_ignore_case" {
  command = plan

  variables {
    databases = { QA_APP = {}, qa_app = {}, qa_skip = {} }
  }

  expect_failures = [var.databases]
}

run "reserved_database_name_ignores_case" {
  command = plan

  variables {
    databases = { ADMIN = {} }
  }

  expect_failures = [var.databases]
}

run "distinct_database_names_keep_their_case" {
  command = plan

  variables {
    databases = { QA_APP = {}, qa_skip = {} }
  }

  assert {
    condition     = toset(aws_paas_service.this.mongodb[0].database[*].name) == toset(["QA_APP", "qa_skip"])
    error_message = "Distinct MongoDB database names must reach the provider with their original capitalization."
  }
}

run "root_volume_rejects_st2" {
  command = plan

  variables {
    root_volume = { type = "st2", size = 64 }
  }

  expect_failures = [var.root_volume]
}

run "root_volume_rejects_st3" {
  command = plan

  variables {
    root_volume = { type = "st3", size = 64 }
  }

  expect_failures = [var.root_volume]
}

run "data_volume_rejects_st2" {
  command = plan

  variables {
    data_volume = { type = "st2", size = 64 }
  }

  expect_failures = [var.data_volume]
}

run "data_volume_rejects_st3" {
  command = plan

  variables {
    data_volume = { type = "st3", size = 64 }
  }

  expect_failures = [var.data_volume]
}

run "sampling_rate_requires_its_full_mongodb_path" {
  command = plan

  variables {
    options = { slowOpSampleRate = "0.5" }
  }

  expect_failures = [var.options]
}
