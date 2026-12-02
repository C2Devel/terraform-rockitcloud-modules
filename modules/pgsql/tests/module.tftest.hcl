mock_provider "aws" {
  mock_resource "aws_paas_pgsql_user" {
    defaults = { user_id = "user-test" }
  }

  mock_resource "aws_paas_pgsql_database" {
    defaults = { database_id = "database-test" }
  }

  mock_data "aws_subnet" {
    defaults = {
      vpc_id            = "vpc-test"
      availability_zone = "ru-a"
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
  name               = "test-pgsql"
  engine_version     = "16"
  instance_type      = "c5.large"
  subnet_ids         = ["subnet-a"]
  security_group_ids = ["sg-test"]
  root_volume        = { type = "gp2", size = 32 }
  data_volume        = { type = "gp2", size = 64 }
}

run "single" {
  command = plan

  assert {
    condition = (
      !aws_paas_pgsql.this.high_availability &&
      !aws_paas_pgsql.this.arbitrator_required &&
      !aws_paas_pgsql.this.delete_interfaces_on_destroy &&
      length(aws_paas_pgsql_user.this) == 0 &&
      length(aws_paas_pgsql_database.this) == 0
    )
    error_message = "The default is a single node with no managed users or databases and with ENI preservation."
  }
}

run "arbitrator_with_interfaces" {
  command = plan

  variables {
    topology              = "arbitrator"
    replication_mode      = "asynchronous"
    subnet_ids            = []
    network_interface_ids = ["eni-a", "eni-b", "eni-arbitrator"]
  }

  assert {
    condition = (
      aws_paas_pgsql.this.high_availability &&
      aws_paas_pgsql.this.arbitrator_required &&
      aws_paas_pgsql.this.pgsql[0].replication_mode == "asynchronous" &&
      length(aws_paas_pgsql.this.network_interface_ids) == 3
    )
    error_message = "The arbitrator topology must enable HA and use three interfaces."
  }
}

run "cluster_with_users_and_database" {
  command = plan

  variables {
    topology         = "cluster"
    replication_mode = "synchronous"
    subnet_ids       = ["subnet-a", "subnet-b", "subnet-c"]
    users = {
      orders_owner   = {}
      orders_reports = { roles = ["pg_monitor"] }
    }
    user_passwords = {
      orders_owner   = "mock-owner"
      orders_reports = "mock-reports"
    }
    databases = {
      orders = {
        owner      = "orders_owner"
        users      = ["orders_reports"]
        encoding   = "UTF8"
        locale     = "ru_RU.UTF-8"
        extensions = ["pg_trgm"]
      }
    }
    parameters = {
      shared_buffers_kib              = 262144
      effective_cache_size_kib        = 524288
      work_mem_kib                    = 4096
      maintenance_work_mem_kib        = 65536
      wal_buffers                     = 1024
      effective_io_concurrency        = 0
      autovacuum_analyze_scale_factor = 0.125
    }
    options = { log_min_duration_statement = "200" }
  }

  override_data {
    target = data.aws_subnet.selected[1]
    values = { availability_zone = "ru-b", vpc_id = "vpc-test" }
  }

  override_data {
    target = data.aws_subnet.selected[2]
    values = { availability_zone = "ru-c", vpc_id = "vpc-test" }
  }

  assert {
    condition = (
      aws_paas_pgsql.this.high_availability &&
      !aws_paas_pgsql.this.arbitrator_required &&
      aws_paas_pgsql.this.instance_qty == 3 &&
      aws_paas_pgsql.this.pgsql[0].replication_mode == "synchronous"
    )
    error_message = "Cluster topology must default to three PostgreSQL nodes."
  }

  assert {
    condition = (
      length(aws_paas_pgsql_user.this) == 2 &&
      length(aws_paas_pgsql_database.this) == 1 &&
      aws_paas_pgsql_database.this["orders"].owner == "orders_owner" &&
      aws_paas_pgsql_database.this["orders"].users == toset(["orders_reports"]) &&
      aws_paas_pgsql_database.this["orders"].extensions == toset(["pg_trgm"]) &&
      aws_paas_pgsql_user.this["orders_reports"].roles == toset(["pg_monitor"])
    )
    error_message = "The plan must include two users and one database with its owner, access, and extension."
  }

  assert {
    condition = (
      aws_paas_pgsql.this.pgsql[0].shared_buffers == "268435456" &&
      aws_paas_pgsql.this.pgsql[0].effective_cache_size == "536870912" &&
      aws_paas_pgsql.this.pgsql[0].work_mem == "4194304" &&
      aws_paas_pgsql.this.pgsql[0].maintenance_work_mem == "67108864" &&
      aws_paas_pgsql.this.pgsql[0].wal_buffers == 1024 &&
      aws_paas_pgsql.this.pgsql[0].effective_io_concurrency == 0 &&
      aws_paas_pgsql.this.pgsql[0].autovacuum_analyze_scale_factor == 0.125 &&
      aws_paas_pgsql.this.pgsql[0].options["log_min_duration_statement"] == "200"
    )
    error_message = "Memory must reach the provider as byte strings, with WAL pages, numbers, and options preserved."
  }
}

run "six_node_cluster" {
  command = plan

  variables {
    topology         = "cluster"
    node_count       = 6
    replication_mode = "synchronous_strict"
  }

  assert {
    condition     = aws_paas_pgsql.this.instance_qty == 6
    error_message = "The cluster topology must accept six nodes."
  }
}

run "too_few_cluster_nodes" {
  command = plan

  variables {
    topology         = "cluster"
    node_count       = 2
    replication_mode = "asynchronous"
  }

  expect_failures = [var.node_count]
}

run "too_many_cluster_nodes" {
  command = plan

  variables {
    topology         = "cluster"
    node_count       = 7
    replication_mode = "asynchronous"
  }

  expect_failures = [var.node_count]
}

run "subnets_and_interfaces_conflict" {
  command = plan

  variables {
    network_interface_ids = ["eni-a"]
  }

  expect_failures = [aws_paas_pgsql.this]
}

run "arbitrator_without_third_interface" {
  command = plan

  variables {
    topology              = "arbitrator"
    replication_mode      = "asynchronous"
    subnet_ids            = []
    network_interface_ids = ["eni-a", "eni-b"]
  }

  expect_failures = [aws_paas_pgsql.this]
}

run "ha_without_replication_mode" {
  command = plan

  variables {
    topology = "cluster"
  }

  expect_failures = [aws_paas_pgsql.this]
}

run "duplicate_availability_zones" {
  command = plan

  variables {
    topology         = "cluster"
    replication_mode = "asynchronous"
    subnet_ids       = ["subnet-a", "subnet-b", "subnet-c"]
  }

  expect_failures = [aws_paas_pgsql.this]
}

run "security_group_in_another_vpc" {
  command = plan

  override_data {
    target = data.aws_security_group.selected[0]
    values = { vpc_id = "vpc-other" }
  }

  expect_failures = [aws_paas_pgsql.this]
}

run "restore_with_external_owner" {
  command = plan

  variables {
    external_user_names = ["existing_owner"]
    databases = {
      orders = {
        owner          = "existing_owner"
        backup_id      = "backup-example"
        backup_db_name = "original_orders"
        backup_enabled = true
      }
    }
    backup_settings = {
      enabled         = true
      bucket_name     = "existing-bucket"
      user_login      = "backup@example.test"
      start_time      = "23:45"
      expiration_days = 15
    }
    auto_disk_expansion    = { condition_value = 80, max_size_gb = 128 }
    monitoring             = { monitor_by = "fm-cluster-monitor", monitoring_labels = { team = "orders" } }
    logging                = { log_to = "fm-cluster-logs", logging_tags = ["orders"] }
    user_data              = "#cloud-config"
    user_data_content_type = "cloud-config"
    timeouts = {
      service  = { update = "75m" }
      database = { create = "45m" }
    }
  }

  assert {
    condition = (
      aws_paas_pgsql_database.this["orders"].owner == "existing_owner" &&
      length(aws_paas_pgsql_database.this["orders"].users) == 0 &&
      aws_paas_pgsql_database.this["orders"].backup_id == "backup-example" &&
      aws_paas_pgsql_database.this["orders"].backup_db_name == "original_orders" &&
      aws_paas_pgsql_database.this["orders"].backup_enabled &&
      aws_paas_pgsql.this.backup_settings[0].start_time == "23:45" &&
      aws_paas_pgsql.this.auto_disk_expansion[0].enabled &&
      aws_paas_pgsql.this.auto_disk_expansion[0].max_size_gb == 128 &&
      aws_paas_pgsql.this.pgsql[0].monitoring[0].monitoring_labels["team"] == "orders" &&
      one(aws_paas_pgsql.this.pgsql[0].logging[0].logging_tags) == "orders" &&
      aws_paas_pgsql.this.user_data_content_type == "cloud-config"
    )
    error_message = "Restore, backup, expansion, integrations, and user data must reach their provider fields."
  }
}

run "partial_restore" {
  command = plan

  variables {
    external_user_names = ["existing_owner"]
    databases = {
      orders = { owner = "existing_owner", backup_id = "backup-example" }
    }
  }

  expect_failures = [aws_paas_pgsql_database.this["orders"]]
}

run "owner_cannot_be_granted_access" {
  command = plan

  variables {
    external_user_names = ["existing_owner"]
    databases = {
      orders = { owner = "existing_owner", users = ["existing_owner"] }
    }
  }

  expect_failures = [aws_paas_pgsql_database.this["orders"]]
}

run "unknown_database_user" {
  command = plan

  variables {
    databases = {
      orders = { owner = "unlisted_owner" }
    }
  }

  expect_failures = [aws_paas_pgsql_database.this["orders"]]
}

run "password_keys_must_match_user_names" {
  command = plan

  variables {
    users          = { app = {} }
    user_passwords = {}
  }

  expect_failures = [aws_paas_pgsql_user.this["app"]]
}

run "password_without_a_managed_user" {
  command = plan

  variables {
    user_passwords = { unrelated = "mock-password" }
  }

  expect_failures = [output.user_ids]
}

run "managed_user_also_declared_external" {
  command = plan

  variables {
    external_user_names = ["app"]
    users               = { app = {} }
    user_passwords      = { app = "mock-password" }
  }

  expect_failures = [aws_paas_pgsql_user.this["app"]]
}

run "password_rejects_backslash" {
  command = plan

  variables {
    users          = { app = {} }
    user_passwords = { app = "mock\\password" }
  }

  expect_failures = [var.user_passwords]
}

run "dedicated_options_are_rejected" {
  command = plan

  variables {
    options = { maxConnections = "400", poolMode = "transaction" }
  }

  expect_failures = [aws_paas_pgsql.this]
}

run "unsupported_user_setting_is_rejected" {
  command = plan

  variables {
    users          = { app = { replication = false } }
    user_passwords = { app = "mock-password" }
  }

  expect_failures = [var.users]
}

run "explicitly_disabled_auto_expansion" {
  command = plan

  variables {
    auto_disk_expansion = { enabled = false, condition_value = 80, max_size_gb = 128 }
  }

  assert {
    condition     = !aws_paas_pgsql.this.auto_disk_expansion[0].enabled
    error_message = "An explicitly disabled expansion policy must reach the provider as disabled."
  }
}

run "disabled_expansion_at_volume_limit_is_rejected" {
  command = plan

  variables {
    data_volume         = { type = "gp2", size = 88 }
    auto_disk_expansion = { enabled = false, condition_value = 70, max_size_gb = 88 }
  }

  expect_failures = [aws_paas_pgsql.this]
}

run "invalid_log_duration_option_is_rejected" {
  command = plan

  variables {
    parameters = { max_connections = 200 }
    options    = { logMinDurationStatement = "1500" }
  }

  expect_failures = [var.options]
}

run "monitoring_option_requires_dedicated_block" {
  command = plan

  variables {
    options = { monitorBy = "fm-cluster-monitor" }
  }

  expect_failures = [aws_paas_pgsql.this]
}

run "shared_buffers_below_minimum" {
  command = plan

  variables {
    parameters = { shared_buffers_kib = 127 }
  }

  expect_failures = [var.parameters]
}

run "unknown_inputs" {
  command = apply

  module {
    source = "./tests/unknown_inputs"
  }

  assert {
    condition     = output.user_ids == tomap({ app = "user-test" }) && output.database_ids == tomap({ app = "database-test" })
    error_message = "Apply-time network IDs, external user names, and passwords must resolve. Outputs must use K2 object IDs."
  }
}
