mock_provider "aws" {
  mock_data "aws_subnet" {
    defaults = {
      vpc_id            = "vpc-test"
      availability_zone = "zone-a"
    }
  }

  mock_data "aws_network_interface" {
    defaults = {
      vpc_id            = "vpc-test"
      availability_zone = "zone-a"
    }
  }

  mock_data "aws_security_group" {
    defaults = {
      vpc_id = "vpc-test"
    }
  }
}

variables {
  name               = "orders-rmq"
  engine_version     = "4.2"
  instance_type      = "c5.large"
  subnet_ids         = ["subnet-a"]
  security_group_ids = ["sg-test"]
  password           = "MockBrokerPassword123"
  data_volume        = { type = "gp2", size = 64 }
}

run "network_mode_is_required" {
  command = plan

  variables {
    subnet_ids = []
  }

  expect_failures = [aws_paas_service.this]
}

run "network_modes_are_exclusive" {
  command = plan

  variables {
    network_interface_ids = ["eni-1"]
  }

  expect_failures = [aws_paas_service.this]
}

run "security_group_is_required" {
  command = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "duplicate_subnet_ids_are_rejected" {
  command = plan

  variables {
    node_count = 3
    subnet_ids = ["subnet-a", "subnet-a", "subnet-b"]
  }

  expect_failures = [var.subnet_ids]
}

run "rejects_two_nodes" {
  command = plan

  variables {
    node_count = 2
  }

  expect_failures = [aws_paas_service.this]
}

run "rejects_ten_nodes" {
  command = plan

  variables {
    node_count = 10
  }

  expect_failures = [aws_paas_service.this]
}

run "rejects_fractional_node_count" {
  command = plan

  variables {
    node_count = 3.5
  }

  expect_failures = [aws_paas_service.this]
}

run "rejects_two_interfaces" {
  command = plan

  variables {
    subnet_ids            = []
    network_interface_ids = ["eni-1", "eni-2"]
  }

  expect_failures = [aws_paas_service.this]
}

run "rejects_eni_count_mismatch" {
  command = plan

  variables {
    node_count            = 4
    subnet_ids            = []
    network_interface_ids = ["eni-1", "eni-2", "eni-3"]
  }

  expect_failures = [aws_paas_service.this]
}

run "rejects_three_subnets_in_same_zone" {
  command = plan

  variables {
    node_count = 3
    subnet_ids = ["subnet-a", "subnet-b", "subnet-c"]
  }

  expect_failures = [aws_paas_service.this]
}

run "io2_requires_iops" {
  command = plan

  variables {
    data_volume = { type = "io2", size = 64 }
  }

  expect_failures = [var.data_volume]
}

run "other_disk_types_reject_iops" {
  command = plan

  variables {
    root_volume = { type = "gp2", iops = 300 }
  }

  expect_failures = [var.root_volume]
}

run "expansion_rejects_unaligned_maximum" {
  command = plan

  variables {
    auto_disk_expansion          = true
    auto_disk_expansion_settings = { condition_value = 80, max_size_gb = 99 }
  }

  expect_failures = [var.auto_disk_expansion_settings]
}

run "expansion_maximum_must_exceed_data_size" {
  command = plan

  variables {
    auto_disk_expansion          = true
    auto_disk_expansion_settings = { condition_value = 70, max_size_gb = 64 }
  }

  expect_failures = [aws_paas_service.this]
}

run "rejects_st2_root_volume" {
  command = plan

  variables {
    root_volume = { type = "st2", size = 32 }
  }

  expect_failures = [var.root_volume]
}

run "rejects_st3_data_volume" {
  command = plan

  variables {
    data_volume = { type = "st3", size = 64 }
  }

  expect_failures = [var.data_volume]
}

run "rejects_null_expansion_switch" {
  command = plan

  variables {
    auto_disk_expansion = null
  }

  expect_failures = [var.auto_disk_expansion]
}

run "rejects_logging_tag_above_256_utf8_bytes" {
  command = plan

  variables {
    logging = "enabled"
    logging_settings = {
      log_to       = "fm-cluster-logs"
      logging_tags = [join("", concat([for i in range(128) : "я"], ["A"]))]
    }
  }

  expect_failures = [var.logging_settings]
}

run "rejects_null_monitoring_switch" {
  command = plan

  variables {
    monitoring = null
  }

  expect_failures = [var.monitoring]
}

run "rejects_null_logging_switch" {
  command = plan

  variables {
    logging = null
  }

  expect_failures = [var.logging]
}

run "rejects_unknown_integration_modes" {
  command = plan

  variables {
    monitoring = "enable"
    logging    = "off"
  }

  expect_failures = [var.monitoring, var.logging]
}

run "enabled_monitoring_requires_receiver" {
  command = plan

  variables {
    monitoring = "enabled"
  }

  expect_failures = [aws_paas_service.this]
}

run "enabled_logging_requires_receiver" {
  command = plan

  variables {
    logging = "enabled"
  }

  expect_failures = [aws_paas_service.this]
}

run "rejects_short_password" {
  command = plan

  variables {
    password = "short"
  }

  expect_failures = [var.password]
}

run "rejects_password_with_backslash" {
  command = plan

  variables {
    password = "Mock\\Password"
  }

  expect_failures = [var.password]
}

run "rejects_internal_load_balancer" {
  command = plan

  variables {
    load_balancers = { internal = {} }
  }

  expect_failures = [var.load_balancers]
}

run "rejects_external_load_balancer" {
  command = plan

  variables {
    load_balancers = { external = { dns_name = "orders" } }
  }

  expect_failures = [var.load_balancers]
}

run "rejects_maintenance_window" {
  command = plan

  variables {
    maintenance_window = { day_of_week = "MON", hour = 3 }
  }

  expect_failures = [var.maintenance_window]
}

run "rejects_service_tags" {
  command = plan

  variables {
    tags = { Name = "orders broker" }
  }

  expect_failures = [var.tags]
}

run "rejects_network_across_vpcs" {
  command = plan

  override_data {
    target = data.aws_security_group.selected[0]
    values = { vpc_id = "vpc-other" }
  }

  expect_failures = [aws_paas_service.this]
}

run "rejects_interfaces_in_two_zones" {
  command = plan

  variables {
    subnet_ids            = []
    network_interface_ids = ["eni-1", "eni-2", "eni-3"]
  }

  override_data {
    target = data.aws_network_interface.selected[2]
    values = { availability_zone = "zone-b", vpc_id = "vpc-test" }
  }

  expect_failures = [aws_paas_service.this]
}

run "rejects_unbalanced_interfaces_in_three_zones" {
  command = plan

  variables {
    subnet_ids            = []
    network_interface_ids = ["eni-1", "eni-2", "eni-3", "eni-4", "eni-5"]
  }

  override_data {
    target = data.aws_network_interface.selected[3]
    values = { availability_zone = "zone-b", vpc_id = "vpc-test" }
  }

  override_data {
    target = data.aws_network_interface.selected[4]
    values = { availability_zone = "zone-c", vpc_id = "vpc-test" }
  }

  expect_failures = [aws_paas_service.this]
}

run "detects_interface_attachment_mismatch" {
  command = apply

  variables {
    subnet_ids            = []
    network_interface_ids = ["eni-requested"]
  }

  override_resource {
    target = aws_paas_service.this
    values = {
      instances = [{ instance_id = "i-broker", interface_id = "eni-different" }]
    }
  }

  expect_failures = [aws_paas_service.this]
}

run "standalone_rejects_two_subnets" {
  command = plan

  variables {
    subnet_ids = ["subnet-a", "subnet-b"]
  }

  expect_failures = [aws_paas_service.this]
}

run "duplicate_interfaces_are_rejected" {
  command = plan

  variables {
    subnet_ids            = []
    network_interface_ids = ["eni-1", "eni-1", "eni-2"]
  }

  expect_failures = [var.network_interface_ids]
}

run "duplicate_security_groups_are_rejected" {
  command = plan

  variables {
    security_group_ids = ["sg-test", "sg-test"]
  }

  expect_failures = [var.security_group_ids]
}

run "rejects_threshold_below_minimum" {
  command = plan

  variables {
    auto_disk_expansion          = true
    auto_disk_expansion_settings = { condition_value = 69, max_size_gb = 256 }
  }

  expect_failures = [var.auto_disk_expansion_settings]
}

run "rejects_threshold_above_maximum" {
  command = plan

  variables {
    auto_disk_expansion          = true
    auto_disk_expansion_settings = { condition_value = 91, max_size_gb = 256 }
  }

  expect_failures = [var.auto_disk_expansion_settings]
}

run "rejects_zero_iops" {
  command = plan

  variables {
    data_volume = { type = "io2", size = 64, iops = 0 }
  }

  expect_failures = [var.data_volume]
}

run "rejects_password_longer_than_32_bytes" {
  command = plan

  variables {
    password = "ááááááááááááááááá"
  }

  expect_failures = [var.password]
}

run "rejects_password_with_hyphen" {
  command = plan

  variables {
    password = "Mock-Password"
  }

  expect_failures = [var.password]
}

run "rejects_password_with_pipe" {
  command = plan

  variables {
    password = "Mock|Password"
  }

  expect_failures = [var.password]
}

run "rejects_password_with_opening_bracket" {
  command = plan

  variables {
    password = "Mock[Password"
  }

  expect_failures = [var.password]
}

run "rejects_password_with_closing_bracket" {
  command = plan

  variables {
    password = "Mock]Password"
  }

  expect_failures = [var.password]
}

run "rejects_password_with_single_quote" {
  command = plan

  variables {
    password = "Mock'Password"
  }

  expect_failures = [var.password]
}

run "rejects_password_with_double_quote" {
  command = plan

  variables {
    password = "Mock\"Password"
  }

  expect_failures = [var.password]
}

run "rejects_password_with_backtick" {
  command = plan

  variables {
    password = "Mock`Password"
  }

  expect_failures = [var.password]
}

run "rejects_password_with_semicolon" {
  command = plan

  variables {
    password = "Mock;Password"
  }

  expect_failures = [var.password]
}
