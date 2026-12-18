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
  name               = "elk-validation"
  engine_version     = "8.17"
  instance_type      = "c5.large"
  subnet_ids         = ["subnet-a"]
  security_group_ids = ["sg-test"]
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
    topology   = "cluster"
    subnet_ids = ["subnet-a", "subnet-a", "subnet-b"]
  }

  expect_failures = [var.subnet_ids]
}

run "fixed_topology_rejects_node_count" {
  command = plan

  variables {
    node_count = 3
  }

  expect_failures = [aws_paas_service.this]
}

run "rejects_two_nodes" {
  command = plan

  variables {
    topology   = "cluster"
    node_count = 2
  }

  expect_failures = [var.node_count]
}

run "rejects_ten_nodes" {
  command = plan

  variables {
    topology   = "cluster"
    node_count = 10
  }

  expect_failures = [var.node_count]
}

run "rejects_fractional_node_count" {
  command = plan

  variables {
    topology   = "cluster"
    node_count = 3.5
  }

  expect_failures = [var.node_count]
}

run "rejects_inferred_count_below_three" {
  command = plan

  variables {
    topology              = "cluster"
    subnet_ids            = []
    network_interface_ids = ["eni-1", "eni-2"]
  }

  expect_failures = [aws_paas_service.this]
}

run "rejects_eni_count_mismatch" {
  command = plan

  variables {
    topology              = "cluster"
    node_count            = 4
    subnet_ids            = []
    network_interface_ids = ["eni-1", "eni-2", "eni-3"]
  }

  expect_failures = [aws_paas_service.this]
}

run "rejects_three_subnets_in_same_zone" {
  command = plan

  variables {
    topology   = "arbitrator"
    subnet_ids = ["subnet-a", "subnet-b", "subnet-c"]
  }

  expect_failures = [aws_paas_service.this]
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

run "root_volume_rejects_nv1" {
  command = plan

  variables {
    root_volume = { type = "nv1", size = 64 }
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

run "data_volume_rejects_nv1" {
  command = plan

  variables {
    data_volume = { type = "nv1", size = 64 }
  }

  expect_failures = [var.data_volume]
}

run "root_io2_requires_iops" {
  command = plan

  variables {
    root_volume = { type = "io2", size = 64 }
  }

  expect_failures = [var.root_volume]
}

run "data_gp2_rejects_iops" {
  command = plan

  variables {
    data_volume = { type = "gp2", size = 64, iops = 300 }
  }

  expect_failures = [var.data_volume]
}

run "data_io2_requires_iops" {
  command = plan

  variables {
    data_volume = { type = "io2", size = 64 }
  }

  expect_failures = [var.data_volume]
}

run "root_gp2_rejects_iops" {
  command = plan

  variables {
    root_volume = { type = "gp2", iops = 300 }
  }

  expect_failures = [var.root_volume]
}

run "expansion_rejects_unaligned_maximum" {
  command = plan

  variables {
    auto_disk_expansion = { condition_value = 80, max_size_gb = 99 }
  }

  expect_failures = [var.auto_disk_expansion]
}

run "expansion_maximum_must_exceed_data_size" {
  command = plan

  variables {
    auto_disk_expansion = { condition_value = 70, max_size_gb = 64 }
  }

  expect_failures = [aws_paas_service.this]
}

run "explicitly_disabled_expansion_is_rejected" {
  command = plan

  variables {
    auto_disk_expansion = { enabled = false, condition_value = 80, max_size_gb = 256 }
  }

  expect_failures = [var.auto_disk_expansion]
}

run "rejects_short_password" {
  command = plan

  variables {
    password = "1234567"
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

run "rejects_password_with_backslash" {
  command = plan

  variables {
    password = "Mock\\Password"
  }

  expect_failures = [var.password]
}

run "anonymous_mode_requires_password" {
  command = plan

  variables {
    allow_anonymous = false
  }

  expect_failures = [aws_paas_service.this]
}

run "anonymous_role_requires_anonymous_access" {
  command = plan

  variables {
    password        = "MockElkPassword123"
    allow_anonymous = false
    anonymous_role  = "viewer"
  }

  expect_failures = [aws_paas_service.this]
}

run "rejects_invalid_anonymous_role" {
  command = plan

  variables {
    password        = "MockElkPassword123"
    allow_anonymous = true
    anonymous_role  = "owner"
  }

  expect_failures = [var.anonymous_role]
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
    load_balancers = { external = { dns_name = "search" } }
  }

  expect_failures = [var.load_balancers]
}

run "rejects_independent_arbitrator_type" {
  command = plan

  variables {
    topology                 = "arbitrator"
    arbitrator_instance_type = "c5.large"
  }

  expect_failures = [var.arbitrator_instance_type]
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
    tags = { Name = "catalog search" }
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
    topology              = "arbitrator"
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
    topology              = "cluster"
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
      instances = [{ instance_id = "i-search", interface_id = "eni-different" }]
    }
  }

  expect_failures = [aws_paas_service.this]
}

run "rejects_duplicate_interfaces" {
  command = plan

  variables {
    network_interface_ids = ["eni-a", "eni-a"]
  }

  expect_failures = [var.network_interface_ids]
}

run "rejects_duplicate_groups" {
  command = plan

  variables {
    security_group_ids = ["sg-a", "sg-a"]
  }

  expect_failures = [var.security_group_ids]
}

run "rejects_blank_group" {
  command = plan

  variables {
    security_group_ids = [" "]
  }

  expect_failures = [var.security_group_ids]
}

run "rejects_long_password" {
  command = plan

  variables {
    password = join("", [for i in range(129) : "a"])
  }

  expect_failures = [var.password]
}

run "rejects_role_without_password" {
  command = plan

  variables {
    anonymous_role = "editor"
  }

  expect_failures = [aws_paas_service.this]
}

run "rejects_empty_monitor" {
  command = plan

  variables {
    monitoring = { monitor_by = " " }
  }

  expect_failures = [var.monitoring]
}

run "rejects_label_key" {
  command = plan

  variables {
    monitoring = { monitor_by = "prom", monitoring_labels = { "a-b" = "x" } }
  }

  expect_failures = [var.monitoring]
}

run "rejects_label_value" {
  command = plan

  variables {
    monitoring = { monitor_by = "prom", monitoring_labels = { team = "é" } }
  }

  expect_failures = [var.monitoring]
}

run "rejects_fractional_iops" {
  command = plan

  variables {
    data_volume = { type = "io2", size = 128, iops = 1.5 }
  }

  expect_failures = [var.data_volume]
}

run "rejects_low_threshold" {
  command = plan

  variables {
    auto_disk_expansion = { condition_value = 69, max_size_gb = 128 }
  }

  expect_failures = [var.auto_disk_expansion]
}

run "rejects_high_threshold" {
  command = plan

  variables {
    auto_disk_expansion = { condition_value = 91, max_size_gb = 128 }
  }

  expect_failures = [var.auto_disk_expansion]
}

run "rejects_empty_key" {
  command = plan

  variables {
    options = { " " = "x" }
  }

  expect_failures = [var.options]
}

run "rejects_null_value" {
  command = plan

  variables {
    options = { x = null }
  }

  expect_failures = [var.options]
}

run "rejects_reserved_option" {
  command = plan

  variables {
    options = { allowAnonymous = "true" }
  }

  expect_failures = [aws_paas_service.this]
}

run "rejects_reserved_top_level" {
  command = plan

  variables {
    options = { internal_balancer_required = "true" }
  }

  expect_failures = [aws_paas_service.this]
}

run "rejects_inferred_count_above_nine" {
  command = plan
  variables {
    topology              = "cluster"
    subnet_ids            = []
    network_interface_ids = [for i in range(10) : "eni-${i}"]
  }
  expect_failures = [aws_paas_service.this]
}

run "arbitrator_requires_an_interface_for_the_third_vm" {
  command = plan
  variables {
    topology              = "arbitrator"
    subnet_ids            = []
    network_interface_ids = ["eni-1", "eni-2"]
  }
  expect_failures = [aws_paas_service.this]
}

run "standalone_rejects_multiple_interfaces" {
  command = plan
  variables {
    subnet_ids            = []
    network_interface_ids = ["eni-1", "eni-2"]
  }
  expect_failures = [aws_paas_service.this]
}

run "standalone_rejects_multiple_subnets" {
  command = plan
  variables {
    subnet_ids = ["subnet-a", "subnet-b"]
  }
  expect_failures = [aws_paas_service.this]
}

run "rejects_mixed_interface_vpcs" {
  command = plan
  variables {
    topology              = "cluster"
    subnet_ids            = []
    network_interface_ids = ["eni-1", "eni-2", "eni-3"]
  }
  override_data {
    target = data.aws_network_interface.selected[1]
    values = { availability_zone = "zone-a", vpc_id = "vpc-other" }
  }
  expect_failures = [aws_paas_service.this]
}
