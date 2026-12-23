mock_provider "aws" {
  mock_data "aws_subnet" {
    defaults = { vpc_id = "vpc-test" }
  }
  mock_data "aws_network_interface" {
    defaults = { vpc_id = "vpc-test" }
  }
  mock_data "aws_security_group" {
    defaults = { vpc_id = "vpc-test" }
  }
}

variables {
  name               = "prom-platform"
  instance_type      = "c5.large"
  subnet_ids         = ["subnet-a"]
  security_group_ids = ["sg-test"]
  data_volume        = { size = 64 }
}

run "reject_mixed_vpcs" {
  command = plan

  variables {
    security_group_ids = ["sg-test", "sg-other"]
  }

  override_data {
    target = data.aws_security_group.selected[1]
    values = { vpc_id = "vpc-other" }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_eni_in_another_vpc" {
  command = plan

  variables {
    subnet_ids            = []
    network_interface_ids = ["eni-other"]
  }

  override_data {
    target = data.aws_network_interface.selected[0]
    values = { vpc_id = "vpc-other" }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_no_network" {
  command = plan

  variables {
    subnet_ids = []
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_both_networks" {
  command = plan

  variables {
    network_interface_ids = ["eni-1"]
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_extra_eni" {
  command = plan

  variables {
    subnet_ids            = []
    network_interface_ids = ["eni-1", "eni-2"]
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_extra_subnet" {
  command = plan

  variables {
    subnet_ids = ["subnet-a", "subnet-b"]
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_wrong_vpc" {
  command = plan

  variables {
    vpc_id = "vpc-other"
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_small_maximum" {
  command = plan

  variables {
    auto_disk_expansion = { max_size_gb = 64, condition_value = 80 }
  }

  expect_failures = [aws_paas_service.this]
}

run "reject_missing_sgs" {
  command = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "reject_duplicate_sgs" {
  command = plan

  variables {
    security_group_ids = ["sg-a", "sg-a"]
  }

  expect_failures = [var.security_group_ids]
}

run "reject_blank_sg" {
  command = plan

  variables {
    security_group_ids = [" "]
  }

  expect_failures = [var.security_group_ids]
}

run "reject_null_sg" {
  command = plan

  variables {
    security_group_ids = [null]
  }

  expect_failures = [var.security_group_ids]
}

run "reject_blank_subnet" {
  command = plan

  variables {
    subnet_ids = [""]
  }

  expect_failures = [var.subnet_ids]
}

run "reject_blank_eni" {
  command = plan

  variables {
    network_interface_ids = [" "]
  }

  expect_failures = [var.network_interface_ids]
}

run "reject_leading_digit" {
  command = plan

  variables {
    name = "1prom"
  }

  expect_failures = [var.name]
}

run "reject_short_name" {
  command = plan

  variables {
    name = "ab"
  }

  expect_failures = [var.name]
}

run "reject_long_name" {
  command = plan

  variables {
    name = "prometheus-with-long-name"
  }

  expect_failures = [var.name]
}

run "reject_empty_label" {
  command = plan

  variables {
    name = "prom..a"
  }

  expect_failures = [var.name]
}

run "reject_label_ends_with_hyphen" {
  command = plan

  variables {
    name = "prom-.a"
  }

  expect_failures = [var.name]
}

run "reject_label_starts_with_hyphen" {
  command = plan

  variables {
    name = "prom.-a"
  }

  expect_failures = [var.name]
}

run "reject_uppercase_name" {
  command = plan

  variables {
    name = "Prom"
  }

  expect_failures = [var.name]
}

run "reject_blank_instance_type" {
  command = plan

  variables {
    instance_type = " "
  }

  expect_failures = [var.instance_type]
}

run "reject_blank_vpc" {
  command = plan

  variables {
    vpc_id = ""
  }

  expect_failures = [var.vpc_id]
}

run "reject_blank_key" {
  command = plan

  variables {
    ssh_key_name = ""
  }

  expect_failures = [var.ssh_key_name]
}

run "reject_zero_data_size" {
  command = plan

  variables {
    data_volume = { size = 0 }
  }

  expect_failures = [var.data_volume]
}

run "reject_fractional_data_size" {
  command = plan

  variables {
    data_volume = { size = 64.5 }
  }

  expect_failures = [var.data_volume]
}

run "reject_unsupported_volume_type" {
  command = plan

  variables {
    data_volume = { size = 64, type = "st2" }
  }

  expect_failures = [var.data_volume]
}

run "reject_gp2_data_iops" {
  command = plan

  variables {
    data_volume = { size = 64, iops = 5 }
  }

  expect_failures = [var.data_volume]
}

run "reject_missing_io2_iops" {
  command = plan

  variables {
    data_volume = { size = 64, type = "io2" }
  }

  expect_failures = [var.data_volume]
}

run "reject_fractional_iops" {
  command = plan

  variables {
    data_volume = { size = 64, type = "io2", iops = 0.5 }
  }

  expect_failures = [var.data_volume]
}

run "reject_negative_root_size" {
  command = plan

  variables {
    root_volume = { size = -1 }
  }

  expect_failures = [var.root_volume]
}

run "reject_unsupported_root_volume_type" {
  command = plan

  variables {
    root_volume = { size = 32, type = "st2" }
  }

  expect_failures = [var.root_volume]
}

run "reject_missing_io2_root_iops" {
  command = plan

  variables {
    root_volume = { size = 48, type = "io2" }
  }

  expect_failures = [var.root_volume]
}

run "reject_zero_root_iops" {
  command = plan

  variables {
    root_volume = { size = 32, type = "io2", iops = 0 }
  }

  expect_failures = [var.root_volume]
}

run "reject_gp2_root_iops" {
  command = plan

  variables {
    root_volume = { size = 32, iops = 10 }
  }

  expect_failures = [var.root_volume]
}

run "reject_threshold_69" {
  command = plan

  variables {
    auto_disk_expansion = { max_size_gb = 128, condition_value = 69 }
  }

  expect_failures = [var.auto_disk_expansion]
}

run "reject_threshold_91" {
  command = plan

  variables {
    auto_disk_expansion = { max_size_gb = 128, condition_value = 91 }
  }

  expect_failures = [var.auto_disk_expansion]
}

run "reject_fractional_threshold" {
  command = plan

  variables {
    auto_disk_expansion = { max_size_gb = 128, condition_value = 75.5 }
  }

  expect_failures = [var.auto_disk_expansion]
}

run "reject_unaligned_maximum" {
  command = plan

  variables {
    auto_disk_expansion = { max_size_gb = 129, condition_value = 80 }
  }

  expect_failures = [var.auto_disk_expansion]
}

run "reject_disabled_policy_object" {
  command = plan

  variables {
    auto_disk_expansion = { max_size_gb = 128, condition_value = 80, enabled = false }
  }

  expect_failures = [var.auto_disk_expansion]
}

run "reject_maintenance_window" {
  command = plan

  variables {
    maintenance_window = { day_of_week = "SUN", hour = 0 }
  }

  expect_failures = [var.maintenance_window]
}

run "reject_service_tags" {
  command = plan

  variables {
    tags = { Name = "Monitoring" }
  }

  expect_failures = [var.tags]
}
