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
    defaults = { vpc_id = "vpc-test" }
  }
}

variables {
  name               = "orders-kafka"
  engine_version     = "3.7.0"
  instance_type      = "c5.large"
  subnet_ids         = ["subnet-a"]
  security_group_ids = ["sg-test"]
  data_volume        = { type = "gp2", size = 8 }
}

run "reject_two_brokers" {
  command = plan

  variables {
    broker_count = 2
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_ten_brokers" {
  command = plan

  variables {
    broker_count = 10
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_fractional_brokers" {
  command = plan

  variables {
    broker_count = 3.5
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_missing_coordinator_profile" {
  command = plan

  variables {
    topology = "dedicated"
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_coordinator_profile_for_combined" {
  command = plan

  variables {
    coordinator = { instance_type = "c5.xlarge", data_volume = { type = "gp2", size = 8 } }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_single_dedicated_broker" {
  command = plan

  variables {
    topology     = "dedicated"
    broker_count = 1
    coordinator  = { instance_type = "c5.xlarge", data_volume = { type = "gp2", size = 8 } }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_wrong_interface_count" {
  command = plan

  variables {
    topology              = "dedicated"
    broker_count          = 5
    coordinator           = { instance_type = "c5.xlarge", data_volume = { type = "gp2", size = 8 } }
    subnet_ids            = []
    network_interface_ids = [for index in range(7) : "eni-${index}"]
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_missing_network" {
  command = plan

  variables {
    subnet_ids = []
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_both_network_modes" {
  command = plan

  variables {
    network_interface_ids = ["eni-1"]
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_duplicate_subnets" {
  command = plan

  variables {
    subnet_ids = ["subnet-a", "subnet-a"]
  }

  expect_failures = [var.subnet_ids]
}

run "reject_duplicate_interfaces" {
  command = plan

  variables {
    subnet_ids            = []
    network_interface_ids = ["eni-1", "eni-1", "eni-2"]
  }

  expect_failures = [var.network_interface_ids]
}

run "reject_duplicate_security_groups" {
  command = plan

  variables {
    security_group_ids = ["sg-test", "sg-test"]
  }

  expect_failures = [var.security_group_ids]
}

run "reject_empty_security_groups" {
  command = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "reject_two_subnets" {
  command = plan

  variables {
    broker_count = 3
    subnet_ids   = ["subnet-a", "subnet-b"]
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_three_subnets_in_one_zone" {
  command = plan

  variables {
    broker_count = 3
    subnet_ids   = ["subnet-a", "subnet-b", "subnet-c"]
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_st2_broker_data_volume" {
  command = plan

  variables {
    data_volume = { type = "st2", size = 32 }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_gp2_between_steps" {
  command = plan

  variables {
    data_volume = { type = "gp2", size = 9 }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_gp2_fractional_size" {
  command = plan

  variables {
    data_volume = { type = "gp2", size = 16.5 }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_missing_io2_iops" {
  command = plan

  variables {
    data_volume = { type = "io2", size = 8 }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_iops_on_gp2" {
  command = plan

  variables {
    data_volume = { type = "gp2", size = 8, iops = 1000 }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_fractional_coordinator_iops" {
  command = plan

  variables {
    topology    = "dedicated"
    coordinator = { instance_type = "c5.large", data_volume = { type = "io2", size = 8, iops = 300.5 } }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_coordinator_disk_below_minimum" {
  command = plan

  variables {
    topology    = "dedicated"
    coordinator = { instance_type = "c5.large", data_volume = { type = "gp2", size = 0 } }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_null_coordinator_data_disk" {
  command = plan

  variables {
    topology    = "dedicated"
    coordinator = { instance_type = "c5.large", data_volume = null }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_k03_coordinator_data_volume_iops" {
  command = plan

  variables {
    topology    = "dedicated"
    coordinator = { instance_type = "c5.large", data_volume = { type = "io2", size = 16, iops = 1000 } }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_io2_iops_below_minimum" {
  command = plan

  variables {
    root_volume = { type = "io2", size = 32, iops = 99 }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_io2_iops_above_absolute_maximum" {
  command = plan

  variables {
    data_volume = { type = "io2", size = 1024, iops = 50001 }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_root_disk_without_io2_iops" {
  command = plan

  variables {
    root_volume = { type = "io2", size = 32 }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_st3_broker_root_volume" {
  command = plan

  variables {
    root_volume = { type = "st3", size = 32 }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_st3_coordinator_data_volume" {
  command = plan

  variables {
    topology    = "dedicated"
    coordinator = { instance_type = "c5.large", data_volume = { type = "st3", size = 32 } }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_st2_coordinator_root_volume" {
  command = plan

  variables {
    topology = "dedicated"
    coordinator = {
      instance_type = "c5.large"
      data_volume   = { type = "gp2", size = 8 }
      root_volume   = { type = "st2", size = 32 }
    }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_unknown_broker_root_volume_type" {
  command = plan

  variables {
    root_volume = { type = "gp3" }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_unknown_coordinator_root_volume_type" {
  command = plan

  variables {
    topology = "dedicated"
    coordinator = {
      instance_type = "c5.large"
      data_volume   = { type = "gp2", size = 8 }
      root_volume   = { type = "gp3" }
    }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_bad_expansion_threshold" {
  command = plan

  variables {
    auto_disk_expansion          = true
    auto_disk_expansion_settings = { condition_value = 69 }
  }

  expect_failures = [var.auto_disk_expansion_settings]
}

run "reject_bad_expansion_size_step" {
  command = plan

  variables {
    auto_disk_expansion          = true
    auto_disk_expansion_settings = { max_size_gb = 17 }
  }

  expect_failures = [var.auto_disk_expansion_settings]
}

run "reject_expansion_limit_at_current_size" {
  command = plan

  variables {
    auto_disk_expansion          = true
    auto_disk_expansion_settings = { max_size_gb = 8 }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_missing_prometheus_service" {
  command = plan

  variables {
    monitoring = "enabled"
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_labels_with_monitoring_disabled" {
  command = plan

  variables {
    monitoring_settings = { monitoring_labels = { app = "orders" } }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_invalid_monitoring_label" {
  command = plan

  variables {
    monitoring_settings = { monitoring_labels = { "app-name" = "orders" } }
  }

  expect_failures = [var.monitoring_settings]
}

run "reject_missing_elk_service" {
  command = plan

  variables {
    logging = "enabled"
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_settings_with_logging_disabled" {
  command = plan

  variables {
    logging_settings = { log_to = "fm-elk" }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_empty_option_key" {
  command = plan

  variables {
    options = { "" = "168" }
  }

  expect_failures = [var.options]
}

run "reject_tls_true" {
  command = plan

  variables {
    tls_enabled = true
  }

  expect_failures = [var.tls_enabled]
}

run "reject_tls_false" {
  command = plan

  variables {
    tls_enabled = false
  }

  expect_failures = [var.tls_enabled]
}

run "reject_tls_in_engine_options" {
  command = plan

  variables {
    options = { tls = "true" }
  }

  expect_failures = [var.options]
}

run "reject_maintenance_window" {
  command = plan

  variables {
    maintenance_window = { day_of_week = "SUN", hour = 3 }
  }

  expect_failures = [var.maintenance_window]
}

run "reject_service_tags" {
  command = plan

  variables {
    tags = { Name = "Orders" }
  }

  expect_failures = [var.tags]
}

run "reject_security_group_in_another_vpc" {
  command = plan

  override_data {
    target = data.aws_security_group.selected[0]
    values = { vpc_id = "vpc-other" }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_interfaces_in_two_zones" {
  command = plan

  variables {
    subnet_ids            = []
    network_interface_ids = ["eni-a", "eni-b", "eni-c"]
  }

  override_data {
    target = data.aws_network_interface.selected[2]
    values = { availability_zone = "zone-b", vpc_id = "vpc-test" }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_unbalanced_interfaces_in_three_zones" {
  command = plan

  variables {
    subnet_ids            = []
    network_interface_ids = ["eni-a", "eni-b", "eni-c", "eni-d", "eni-e"]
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
