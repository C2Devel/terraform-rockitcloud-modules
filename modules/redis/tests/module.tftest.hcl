mock_provider "aws" {
  mock_resource "aws_paas_service" {
    defaults = { vpc_id = "vpc-test" }
  }

  mock_data "aws_subnet" {
    defaults = {
      vpc_id            = "vpc-test"
      availability_zone = "ru-a"
    }
  }

  mock_data "aws_network_interface" {
    defaults = {
      vpc_id            = "vpc-test"
      availability_zone = "ru-a"
    }
  }

  mock_data "aws_security_group" {
    defaults = { vpc_id = "vpc-test" }
  }
}

variables {
  name               = "test-redis"
  engine_version     = "7.2"
  topology           = "standalone"
  instance_type      = "c5.large"
  subnet_ids         = ["subnet-a"]
  security_group_ids = ["sg-test"]
  data_volume        = { type = "gp2", size = 64 }
}

run "standalone_defaults" {
  command = plan

  assert {
    condition = (
      !aws_paas_service.this.high_availability &&
      local.topology.instance_qty == null &&
      aws_paas_service.this.redis[0].cluster_type == null &&
      aws_paas_service.this.redis[0].class == "cacher" &&
      aws_paas_service.this.redis[0].databases == 16 &&
      aws_paas_service.this.redis[0].maxmemory_policy == "noeviction" &&
      aws_paas_service.this.redis[0].tcp_backlog == 511 &&
      aws_paas_service.this.redis[0].tcp_keepalive == 300 &&
      aws_paas_service.this.redis[0].timeout == 0
    )
    error_message = "standalone must omit clustering settings and use the documented Redis defaults."
  }

  assert {
    condition = (
      aws_paas_service.this.redis[0].persistence_rdb &&
      !aws_paas_service.this.redis[0].persistence_aof &&
      aws_paas_service.this.delete_interfaces_on_destroy &&
      aws_paas_service.this.root_volume[0].type == "st2" &&
      aws_paas_service.this.root_volume[0].size == 32 &&
      length(aws_paas_service.this.auto_disk_expansion) == 0 &&
      length(aws_paas_service.this.redis[0].monitoring) == 0 &&
      length(aws_paas_service.this.redis[0].logging) == 0
    )
    error_message = "The default plan must enable RDB, delete interfaces on destroy, and omit optional blocks."
  }
}

run "preserve_automatically_created_interfaces_when_requested" {
  command = plan

  variables {
    delete_interfaces_on_destroy = false
  }

  assert {
    condition     = !aws_paas_service.this.delete_interfaces_on_destroy
    error_message = "An explicit false must preserve the interfaces K2 creates from the specified subnets."
  }
}

run "sentinel_in_three_subnets" {
  command = plan

  variables {
    topology      = "sentinel_3"
    service_class = "database"
    subnet_ids    = ["subnet-a", "subnet-b", "subnet-c"]
  }

  override_data {
    target = data.aws_subnet.selected[1]
    values = { vpc_id = "vpc-test", availability_zone = "ru-b" }
  }

  override_data {
    target = data.aws_subnet.selected[2]
    values = { vpc_id = "vpc-test", availability_zone = "ru-c" }
  }

  assert {
    condition = (
      aws_paas_service.this.high_availability &&
      aws_paas_service.this.instance_qty == 3 &&
      aws_paas_service.this.redis[0].cluster_type == "sentinel" &&
      aws_paas_service.this.redis[0].class == "database" &&
      aws_paas_service.this.redis[0].databases == null &&
      aws_paas_service.this.subnet_ids == toset(["subnet-a", "subnet-b", "subnet-c"])
    )
    error_message = "Sentinel must use three HA nodes, the database class, and the specified subnets."
  }
}

run "native_three_in_one_zone" {
  command = plan

  variables {
    topology              = "native_3"
    subnet_ids            = []
    network_interface_ids = ["eni-a", "eni-b", "eni-c"]
  }

  assert {
    condition = (
      aws_paas_service.this.high_availability &&
      aws_paas_service.this.instance_qty == 3 &&
      aws_paas_service.this.redis[0].cluster_type == "native" &&
      !aws_paas_service.this.delete_interfaces_on_destroy &&
      aws_paas_service.this.network_interface_ids == toset(["eni-a", "eni-b", "eni-c"])
    )
    error_message = "native_3 must use three HA nodes with the specified interfaces and preserve those interfaces by default."
  }
}

run "native_six_evenly_distributed" {
  command = plan

  variables {
    topology                     = "native_6"
    subnet_ids                   = []
    network_interface_ids        = ["eni-a1", "eni-a2", "eni-b1", "eni-b2", "eni-c1", "eni-c2"]
    delete_interfaces_on_destroy = true
  }

  override_data {
    target = data.aws_network_interface.selected[2]
    values = { vpc_id = "vpc-test", availability_zone = "ru-b" }
  }

  override_data {
    target = data.aws_network_interface.selected[3]
    values = { vpc_id = "vpc-test", availability_zone = "ru-b" }
  }

  override_data {
    target = data.aws_network_interface.selected[4]
    values = { vpc_id = "vpc-test", availability_zone = "ru-c" }
  }

  override_data {
    target = data.aws_network_interface.selected[5]
    values = { vpc_id = "vpc-test", availability_zone = "ru-c" }
  }

  assert {
    condition = (
      aws_paas_service.this.high_availability &&
      aws_paas_service.this.instance_qty == 6 &&
      aws_paas_service.this.redis[0].cluster_type == "native" &&
      length(aws_paas_service.this.network_interface_ids) == 6 &&
      aws_paas_service.this.delete_interfaces_on_destroy
    )
    error_message = "native_6 must accept two interfaces per zone and pass through the deletion flag."
  }
}

run "redis_settings_and_integrations" {
  command = plan

  variables {
    engine_version      = "8.4"
    ssh_key_name        = "test-key"
    password            = "test-password"
    persistence_rdb     = false
    persistence_aof     = true
    data_volume         = { type = "io2", size = 64, iops = 1000 }
    auto_disk_expansion = { condition_value = 80, max_size_gb = 128 }
    parameters          = { databases = 32, maxmemory_policy = "allkeys-lru", timeout = 60, tcp_backlog = 512, tcp_keepalive = 0 }
    options             = { hz = "20", activeDefrag = "yes" }
    monitoring          = { monitor_by = "prometheus-test", monitoring_labels = { app = "orders" } }
    logging             = { log_to = "elk-test", logging_tags = ["orders", "redis"] }
  }

  assert {
    condition = (
      aws_paas_service.this.redis[0].version == "8.4" &&
      aws_paas_service.this.ssh_key_name == "test-key" &&
      aws_paas_service.this.redis[0].password == var.password &&
      !aws_paas_service.this.redis[0].persistence_rdb &&
      aws_paas_service.this.redis[0].persistence_aof &&
      aws_paas_service.this.redis[0].databases == 32 &&
      aws_paas_service.this.redis[0].maxmemory_policy == "allkeys-lru" &&
      aws_paas_service.this.redis[0].timeout == 60 &&
      aws_paas_service.this.redis[0].tcp_backlog == 512 &&
      aws_paas_service.this.redis[0].tcp_keepalive == 0 &&
      aws_paas_service.this.redis[0].options == var.options
    )
    error_message = "Explicit Redis settings must pass through, including false, zero, and unchanged option keys."
  }

  assert {
    condition = (
      aws_paas_service.this.data_volume[0].iops == 1000 &&
      aws_paas_service.this.auto_disk_expansion[0].enabled &&
      aws_paas_service.this.auto_disk_expansion[0].condition_value == 80 &&
      aws_paas_service.this.auto_disk_expansion[0].max_size_gb == 128 &&
      aws_paas_service.this.redis[0].monitoring[0].monitor_by == "prometheus-test" &&
      aws_paas_service.this.redis[0].monitoring[0].monitoring_labels["app"] == "orders" &&
      aws_paas_service.this.redis[0].logging[0].log_to == "elk-test" &&
      aws_paas_service.this.redis[0].logging[0].logging_tags == toset(["orders", "redis"])
    )
    error_message = "The plan must include disk expansion and both integrations with the supplied settings."
  }
}

run "conflicting_network_inputs" {
  command = plan

  variables {
    network_interface_ids = ["eni-a"]
  }

  expect_failures = [aws_paas_service.this]
}

run "wrong_interface_count" {
  command = plan

  variables {
    topology              = "native_6"
    subnet_ids            = []
    network_interface_ids = ["eni-a", "eni-b", "eni-c"]
  }

  expect_failures = [aws_paas_service.this]
}

run "subnets_in_same_zone" {
  command = plan

  variables {
    topology   = "sentinel_3"
    subnet_ids = ["subnet-a", "subnet-b", "subnet-c"]
  }

  expect_failures = [aws_paas_service.this]
}

run "uneven_interface_distribution" {
  command = plan

  variables {
    topology              = "native_6"
    subnet_ids            = []
    network_interface_ids = ["eni-a1", "eni-a2", "eni-a3", "eni-b1", "eni-b2", "eni-c1"]
  }

  override_data {
    target = data.aws_network_interface.selected[3]
    values = { vpc_id = "vpc-test", availability_zone = "ru-b" }
  }

  override_data {
    target = data.aws_network_interface.selected[4]
    values = { vpc_id = "vpc-test", availability_zone = "ru-b" }
  }

  override_data {
    target = data.aws_network_interface.selected[5]
    values = { vpc_id = "vpc-test", availability_zone = "ru-c" }
  }

  expect_failures = [aws_paas_service.this]
}

run "security_group_in_other_vpc" {
  command = plan

  override_data {
    target = data.aws_security_group.selected[0]
    values = { vpc_id = "vpc-other" }
  }

  expect_failures = [aws_paas_service.this]
}

run "duplicate_security_groups" {
  command = plan

  variables {
    security_group_ids = ["sg-test", "sg-test"]
  }

  expect_failures = [var.security_group_ids]
}

run "databases_on_ha" {
  command = plan

  variables {
    topology   = "sentinel_3"
    parameters = { databases = 16 }
  }

  expect_failures = [aws_paas_service.this]
}

run "invalid_password" {
  command = plan

  variables {
    password = "mock#password"
  }

  expect_failures = [var.password]
}

run "dedicated_camel_case_option" {
  command = plan

  variables {
    options = { maxmemoryPolicy = "allkeys-lru" }
  }

  expect_failures = [aws_paas_service.this]
}

run "dedicated_underscore_option" {
  command = plan

  variables {
    options = { tcp_keepalive = "60" }
  }

  expect_failures = [var.options]
}

run "dedicated_hyphenated_option" {
  command = plan

  variables {
    options = { persistence-rdb = "no" }
  }

  expect_failures = [var.options]
}

run "dotted_option" {
  command = plan

  variables {
    options = { "some.option" = "yes" }
  }

  expect_failures = [var.options]
}

run "dedicated_appendonly_directive" {
  command = plan

  variables {
    persistence_aof = false
    options         = { appendonly = "yes" }
  }

  expect_failures = [aws_paas_service.this]
}

run "dedicated_cluster_enabled_directive" {
  command = plan

  variables {
    options = { clusterEnabled = "yes" }
  }

  expect_failures = [aws_paas_service.this]
}

run "invalid_advanced_directive_name" {
  command = plan

  variables {
    options = { "active defrag" = "yes" }
  }

  expect_failures = [var.options]
}

run "invalid_monitoring_label_name" {
  command = plan

  variables {
    monitoring = { monitor_by = "prometheus-test", monitoring_labels = { "app.name" = "redis" } }
  }

  expect_failures = [var.monitoring]
}

run "invalid_monitoring_label_value" {
  command = plan

  variables {
    monitoring = { monitor_by = "prometheus-test", monitoring_labels = { app = "caf\u00e9" } }
  }

  expect_failures = [var.monitoring]
}

run "io2_without_iops" {
  command = plan

  variables {
    data_volume = { type = "io2", size = 64 }
  }

  expect_failures = [aws_paas_service.this]
}

run "expansion_maximum_below_disk_size" {
  command = plan

  variables {
    auto_disk_expansion = { condition_value = 80, max_size_gb = 56 }
  }

  expect_failures = [aws_paas_service.this]
}

run "unsupported_maxmemory_even_at_zero" {
  command = plan

  variables {
    parameters = { maxmemory_mib = 0 }
  }

  expect_failures = [var.parameters]
}

run "unsupported_load_balancers" {
  command = plan

  variables {
    load_balancers = { internal = {} }
  }

  expect_failures = [var.load_balancers]
}

run "unsupported_maintenance_window" {
  command = plan

  variables {
    maintenance_window = { day_of_week = "SUN", hour = 3 }
  }

  expect_failures = [var.maintenance_window]
}

run "unsupported_tags" {
  command = plan

  variables {
    tags = { Name = "Test Redis" }
  }

  expect_failures = [var.tags]
}

run "native_interfaces_reported_in_a_different_order" {
  command = apply

  variables {
    topology              = "native_3"
    subnet_ids            = []
    network_interface_ids = ["eni-a", "eni-b", "eni-c"]
  }

  override_resource {
    target = aws_paas_service.this
    values = {
      instances = [{ interface_id = "eni-c" }, { interface_id = "eni-a" }, { interface_id = "eni-b" }]
    }
  }

  assert {
    condition     = toset([for node in output.instances : node.interface_id]) == toset(var.network_interface_ids)
    error_message = "All requested interfaces must be attached regardless of node order."
  }
}

run "provider_keeps_previous_interface_after_edit" {
  command = plan

  variables {
    topology              = "native_3"
    subnet_ids            = []
    network_interface_ids = ["eni-a", "eni-b", "eni-new"]
  }

  override_resource {
    target = aws_paas_service.this
    values = {
      instances = [{ interface_id = "eni-a" }, { interface_id = "eni-b" }, { interface_id = "eni-c" }]
    }
  }

  expect_failures = [aws_paas_service.this]
}

run "network_ids_known_after_apply" {
  command = apply

  module {
    source = "./tests/unknown_inputs"
  }

  override_resource {
    target = module.redis.aws_paas_service.this
    values = { vpc_id = "vpc-test", instances = [{ interface_id = "eni-new" }] }
  }

  assert {
    condition     = output.vpc_id == "vpc-test"
    error_message = "The service must resolve its network lookups after the caller's IDs become known."
  }
}
