mock_provider "aws" {
  mock_data "aws_network_interface" {
    defaults = { vpc_id = "vpc-test" }
  }

  mock_data "aws_subnet" {
    defaults = { vpc_id = "vpc-test" }
  }

  mock_data "aws_security_group" {
    defaults = { vpc_id = "vpc-test" }
  }
}

variables {
  name               = "test-mysql"
  vendor             = "mysql"
  engine_version     = "8.0"
  vpc_id             = "vpc-test"
  subnet_ids         = ["subnet-test"]
  security_group_ids = ["sg-test"]
  instance_type      = "c5.large"
  ssh_key_name       = "test-key"
  root_volume        = { type = "gp2", size = 32 }
  data_volume        = { type = "gp2", size = 64 }
}

run "standalone" {
  command = plan

  assert {
    condition     = !aws_paas_service.this.high_availability && !aws_paas_service.this.arbitrator_required
    error_message = "Standalone must disable HA and the arbitrator."
  }
}

run "ha" {
  command = plan

  variables {
    topology = "ha"
  }

  assert {
    condition     = aws_paas_service.this.high_availability && !aws_paas_service.this.arbitrator_required
    error_message = "HA must enable high availability without an arbitrator."
  }
}

run "arbitrator" {
  command = plan

  variables {
    topology = "arbitrator"
  }

  assert {
    condition     = aws_paas_service.this.high_availability && aws_paas_service.this.arbitrator_required
    error_message = "The arbitrator topology must enable both flags."
  }
}

run "unsupported_tls" {
  command = plan

  variables {
    tls = { enabled = true }
  }

  expect_failures = [aws_paas_service.this]
}

run "unsupported_tls_enforce" {
  command = plan

  variables {
    tls = { enabled = true, enforce = true }
  }

  expect_failures = [aws_paas_service.this]
}

run "users_and_engine_parameters" {
  command = plan

  variables {
    mysql_parameters = {
      bin_log_enabled                = false
      innodb_flush_log_at_trx_commit = 0
    }
    users          = { app = { name = "app" } }
    user_passwords = { app = "mock-password" }
    databases = {
      app = { name = "app", users = { app = { privileges = ["SELECT"] } } }
    }
  }

  assert {
    condition = (
      aws_paas_service.this.mysql[0].bin_log_enabled == "false" &&
      aws_paas_service.this.mysql[0].innodb_flush_log_at_trx_commit == 0 &&
      one(one(aws_paas_service.this.mysql[0].database).user).name == "app"
    )
    error_message = "The engine settings and the grant must be preserved in the plan."
  }
}

run "explicit_null_uses_defaults" {
  command = plan
  variables {
    topology                     = null
    network_interface_ids        = null
    mysql_parameters             = null
    options                      = null
    galera_options               = null
    users                        = null
    user_passwords               = null
    databases                    = null
    tags                         = null
    delete_interfaces_on_destroy = null
  }
  assert {
    condition     = !aws_paas_service.this.high_availability && !aws_paas_service.this.delete_interfaces_on_destroy && length(aws_paas_service.this.mysql[0].user) == 0
    error_message = "Explicit null must use non-null defaults."
  }
}

run "existing_interface" {
  command = plan
  variables {
    subnet_ids            = null
    network_interface_ids = ["eni-test"]
  }
  assert {
    condition     = aws_paas_service.this.network_interface_ids == toset(["eni-test"]) && length(data.aws_subnet.selected) == 0
    error_message = "The ENI path must not query subnets."
  }
}

run "nullable_parameter_adapter" {
  command = plan
  variables {
    topology = "ha"
    mysql_parameters = {
      bin_log_enabled                = false
      gcs_fc_master_slave            = false
      gcs_fc_single_primary          = true
      innodb_buffer_pool_size        = 134217728
      innodb_io_capacity             = 100
      innodb_io_capacity_max         = 200
      innodb_log_file_size           = 4194304
      max_connect_errors             = 1
      max_heap_table_size            = 16384
      tmp_table_size                 = 16384
      innodb_flush_log_at_trx_commit = 0
    }
  }
  assert {
    condition = (
      aws_paas_service.this.mysql[0].gcs_fc_master_slave == "false" &&
      aws_paas_service.this.mysql[0].gcs_fc_single_primary == "true" &&
      aws_paas_service.this.mysql[0].innodb_buffer_pool_size == "134217728" &&
      aws_paas_service.this.mysql[0].innodb_io_capacity == "100" &&
      aws_paas_service.this.mysql[0].innodb_io_capacity_max == "200" &&
      aws_paas_service.this.mysql[0].innodb_log_file_size == "4194304" &&
      aws_paas_service.this.mysql[0].max_connect_errors == "1" &&
      aws_paas_service.this.mysql[0].max_heap_table_size == "16384" &&
      aws_paas_service.this.mysql[0].tmp_table_size == "16384" &&
      aws_paas_service.this.mysql[0].innodb_flush_log_at_trx_commit == 0
    )
    error_message = "Nullable provider fields must retain explicit booleans and numbers."
  }
}

run "omitted_parameters_remain_null_in_adapter" {
  command = plan
  assert {
    condition     = alltrue([for value in values(local.provider_mysql_parameters) : value == null])
    error_message = "The adapter must not turn omitted values into false, zero or empty strings."
  }
}

run "optional_blocks" {
  command = plan
  variables {
    auto_disk_expansion    = { enabled = true, condition_value = 80, max_size_gb = 128 }
    backup_settings        = { enabled = true, bucket_name = "backup-test", user_login = "backup-user", start_time = "03:00", expiration_days = 7 }
    monitoring             = { monitor_by = "monitor-test", monitoring_labels = { app = "mysql" } }
    logging                = { log_to = "logging-test", logging_tags = ["mysql"] }
    user_data              = "echo test"
    user_data_content_type = "x-shellscript"
    timeouts               = { create = "90m", update = "60m", delete = "45m" }
  }
  assert {
    condition = (
      aws_paas_service.this.auto_disk_expansion[0].max_size_gb == 128 &&
      aws_paas_service.this.backup_settings[0].start_time == "03:00" &&
      aws_paas_service.this.mysql[0].monitoring[0].monitor_by == "monitor-test" &&
      aws_paas_service.this.mysql[0].monitoring[0].monitoring_labels["app"] == "mysql" &&
      aws_paas_service.this.mysql[0].logging[0].log_to == "logging-test" &&
      aws_paas_service.this.mysql[0].logging[0].logging_tags == toset(["mysql"]) &&
      aws_paas_service.this.timeouts.create == "90m" &&
      aws_paas_service.this.user_data == "echo test"
    )
    error_message = "Optional blocks and service settings must reach the provider."
  }
}

run "invalid_topology" {
  command = plan
  variables {
    topology = "invalid"
  }
  expect_failures = [var.topology]
}

run "no_network" {
  command = plan
  variables {
    subnet_ids = []
  }
  expect_failures = [aws_paas_service.this]
}

run "both_network_modes" {
  command = plan
  variables {
    network_interface_ids = ["eni-test"]
  }
  expect_failures = [aws_paas_service.this]
}

run "standalone_multiple_subnets" {
  command = plan
  variables {
    subnet_ids = ["subnet-a", "subnet-b"]
  }
  expect_failures = [aws_paas_service.this]
}

run "ha_two_subnets" {
  command = plan
  variables {
    topology   = "ha"
    subnet_ids = ["subnet-a", "subnet-b"]
  }
  expect_failures = [aws_paas_service.this]
}

run "ha_one_interface" {
  command = plan
  variables {
    topology              = "ha"
    subnet_ids            = []
    network_interface_ids = ["eni-test"]
  }
  expect_failures = [aws_paas_service.this]
}

run "wrong_vpc" {
  command = plan
  variables {
    vpc_id = "vpc-other"
  }
  expect_failures = [aws_paas_service.this]
}

run "empty_security_groups" {
  command = plan
  variables {
    security_group_ids = []
  }
  expect_failures = [var.security_group_ids]
}

run "missing_password" {
  command = plan
  variables {
    users = { app = { name = "app" } }
  }
  expect_failures = [aws_paas_service.this]
}

run "extra_password" {
  command = plan
  variables {
    user_passwords = { app = "mock-password" }
  }
  expect_failures = [aws_paas_service.this]
}

run "unknown_grant_user" {
  command = plan
  variables {
    databases = { app = { name = "app", users = { absent = {} } } }
  }
  expect_failures = [aws_paas_service.this]
}

run "fractional_volume" {
  command = plan
  variables {
    data_volume = { type = "gp2", size = 32.5 }
  }
  expect_failures = [aws_paas_service.this]
}

run "io2_missing_iops" {
  command = plan
  variables {
    data_volume = { type = "io2", size = 32 }
  }
  expect_failures = [aws_paas_service.this]
}

run "iops_without_io2" {
  command = plan
  variables {
    data_volume = { type = "gp2", size = 32, iops = 100 }
  }
  expect_failures = [aws_paas_service.this]
}

run "invalid_expansion" {
  command = plan
  variables {
    auto_disk_expansion = { condition_value = 80, max_size_gb = 64 }
  }
  expect_failures = [aws_paas_service.this]
}

run "incomplete_backup" {
  command = plan
  variables {
    backup_settings = { enabled = true }
  }
  expect_failures = [aws_paas_service.this]
}

run "unpaired_user_data" {
  command = plan
  variables {
    user_data = "echo test"
  }
  expect_failures = [aws_paas_service.this]
}

run "unsupported_load_balancers" {
  command = plan
  variables {
    load_balancers = { internal = { enabled = true } }
  }
  expect_failures = [aws_paas_service.this]
}

run "unsupported_external_load_balancer" {
  command = plan

  variables {
    load_balancers = { external = { enabled = true } }
  }

  expect_failures = [aws_paas_service.this]
}

run "unsupported_tags" {
  command = plan
  variables {
    tags = { Name = "test" }
  }
  expect_failures = [aws_paas_service.this]
}

run "unsupported_display_name" {
  command = plan
  variables {
    display_name = "test"
  }
  expect_failures = [aws_paas_service.this]
}

run "three_availability_zones" {
  command = plan
  variables {
    topology   = "ha"
    subnet_ids = ["subnet-a", "subnet-b", "subnet-c"]
  }
  override_data {
    target = data.aws_subnet.selected[0]
    values = { vpc_id = "vpc-test", availability_zone = "zone-a" }
  }
  override_data {
    target = data.aws_subnet.selected[1]
    values = { vpc_id = "vpc-test", availability_zone = "zone-b" }
  }
  override_data {
    target = data.aws_subnet.selected[2]
    values = { vpc_id = "vpc-test", availability_zone = "zone-c" }
  }
}

run "duplicate_availability_zone" {
  command = plan
  variables {
    topology   = "ha"
    subnet_ids = ["subnet-a", "subnet-b", "subnet-c"]
  }
  override_data {
    target = data.aws_subnet.selected
    values = { vpc_id = "vpc-test", availability_zone = "zone-a" }
  }
  expect_failures = [aws_paas_service.this]
}

run "subnet_and_password_known_after_apply" {
  command = plan
  module {
    source = "./tests/unknown_inputs"
  }
}

run "interface_and_password_known_after_apply" {
  command = plan
  module {
    source = "./tests/unknown_inputs"
  }
  variables {
    use_interfaces = true
  }
}

run "duplicate_user_name_across_hosts" {
  command = plan
  variables {
    users = {
      any_client = { name = "reader" }
      one_client = { name = "reader", host = "192.0.2.10" }
    }
    user_passwords = { any_client = "mock-password", one_client = "mock-password" }
  }
  expect_failures = [var.users]
}

run "explicit_wildcard_host" {
  command = plan
  variables {
    users          = { reader = { name = "reader", host = "%" } }
    user_passwords = { reader = "mock-password" }
  }
  expect_failures = [var.users]
}

run "repeated_interface_id" {
  command = plan
  variables {
    topology              = "ha"
    subnet_ids            = []
    network_interface_ids = ["eni-a", "eni-b", "eni-a"]
  }
  expect_failures = [var.network_interface_ids]
}
