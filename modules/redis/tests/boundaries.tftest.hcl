mock_provider "aws" {
  mock_data "aws_subnet" {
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
  name               = "redis-boundaries"
  engine_version     = "7.2"
  topology           = "standalone"
  instance_type      = "c5.large"
  subnet_ids         = ["subnet-a"]
  security_group_ids = ["sg-test"]
  data_volume        = { type = "gp2", size = 64 }
}

run "minimum_valid_values" {
  command = plan

  variables {
    name                = "a.b"
    password            = "12345678"
    parameters          = { tcp_backlog = 1, databases = 1 }
    auto_disk_expansion = { condition_value = 70, max_size_gb = 72 }
    monitoring          = { monitor_by = "prometheus-test", monitoring_labels = { test = "" } }
  }

  assert {
    condition = (
      aws_paas_service.this.name == "a.b" &&
      length(aws_paas_service.this.redis[0].password) == 8 &&
      aws_paas_service.this.redis[0].tcp_backlog == 1 &&
      aws_paas_service.this.redis[0].databases == 1 &&
      aws_paas_service.this.auto_disk_expansion[0].condition_value == 70 &&
      aws_paas_service.this.auto_disk_expansion[0].max_size_gb == 72 &&
      aws_paas_service.this.redis[0].monitoring[0].monitoring_labels["test"] == ""
    )
    error_message = "The minimum valid values and the empty monitoring label must reach the resource."
  }
}

run "maximum_valid_values" {
  command = plan

  variables {
    name                = "rrrrrrrrrrrrrrrrrrrr"
    password            = "pppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppp"
    parameters          = { tcp_backlog = 4096, databases = 2147483647 }
    auto_disk_expansion = { condition_value = 90, max_size_gb = 128 }
    monitoring = {
      monitor_by        = "prometheus-test"
      monitoring_labels = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = "value" }
    }
  }

  assert {
    condition = (
      length(aws_paas_service.this.name) == 20 &&
      length(aws_paas_service.this.redis[0].password) == 128 &&
      aws_paas_service.this.redis[0].tcp_backlog == 4096 &&
      aws_paas_service.this.redis[0].databases == 2147483647 &&
      aws_paas_service.this.auto_disk_expansion[0].condition_value == 90 &&
      length(keys(aws_paas_service.this.redis[0].monitoring[0].monitoring_labels)[0]) == 64
    )
    error_message = "The maximum valid values must reach the resource."
  }
}

run "monitoring_without_labels" {
  command = plan

  variables {
    monitoring = { monitor_by = "prometheus-test" }
  }

  assert {
    condition = (
      aws_paas_service.this.redis[0].monitoring[0].monitor_by == "prometheus-test" &&
      length(coalesce(aws_paas_service.this.redis[0].monitoring[0].monitoring_labels, {})) == 0
    )
    error_message = "Monitoring must accept and forward a service ID with no labels."
  }
}

run "name_below_minimum" {
  command = plan

  variables {
    name = "ab"
  }

  expect_failures = [var.name]
}

run "name_above_maximum" {
  command = plan

  variables {
    name = "rrrrrrrrrrrrrrrrrrrrr"
  }

  expect_failures = [var.name]
}

run "password_below_minimum" {
  command = plan

  variables {
    password = "1234567"
  }

  expect_failures = [var.password]
}

run "password_above_maximum" {
  command = plan

  variables {
    password = "ppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppp"
  }

  expect_failures = [var.password]
}

run "password_with_single_quote" {
  command = plan

  variables {
    password = "password'"
  }

  expect_failures = [var.password]
}

run "password_with_double_quote" {
  command = plan

  variables {
    password = "password\""
  }

  expect_failures = [var.password]
}

run "password_with_backtick" {
  command = plan

  variables {
    password = "password`"
  }

  expect_failures = [var.password]
}

run "password_with_backslash" {
  command = plan

  variables {
    password = "password\\"
  }

  expect_failures = [var.password]
}

run "password_with_hash" {
  command = plan

  variables {
    password = "password#"
  }

  expect_failures = [var.password]
}

run "tcp_backlog_below_minimum" {
  command = plan

  variables {
    parameters = { tcp_backlog = 0 }
  }

  expect_failures = [var.parameters]
}

run "tcp_backlog_above_maximum" {
  command = plan

  variables {
    parameters = { tcp_backlog = 4097 }
  }

  expect_failures = [var.parameters]
}

run "databases_below_minimum" {
  command = plan

  variables {
    parameters = { databases = 0 }
  }

  expect_failures = [var.parameters]
}

run "fractional_databases" {
  command = plan

  variables {
    parameters = { databases = 1.5 }
  }

  expect_failures = [var.parameters]
}

run "expansion_threshold_below_minimum" {
  command = plan

  variables {
    auto_disk_expansion = { condition_value = 69, max_size_gb = 128 }
  }

  expect_failures = [var.auto_disk_expansion]
}

run "expansion_threshold_above_maximum" {
  command = plan

  variables {
    auto_disk_expansion = { condition_value = 91, max_size_gb = 128 }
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

run "expansion_maximum_not_multiple_of_eight" {
  command = plan

  variables {
    auto_disk_expansion = { condition_value = 80, max_size_gb = 73 }
  }

  expect_failures = [var.auto_disk_expansion]
}

run "empty_security_groups" {
  command = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "missing_network_inputs" {
  command = plan

  variables {
    subnet_ids = []
  }

  expect_failures = [aws_paas_service.this]
}

run "invalid_service_class" {
  command = plan

  variables {
    service_class = "storage"
  }

  expect_failures = [var.service_class]
}

run "invalid_topology" {
  command = plan

  variables {
    topology = "sentinel_6"
  }

  expect_failures = [var.topology]
}

run "monitoring_label_above_maximum" {
  command = plan

  variables {
    monitoring = { monitor_by = "prometheus-test", monitoring_labels = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = "value" } }
  }

  expect_failures = [var.monitoring]
}
