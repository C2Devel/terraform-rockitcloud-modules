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

run "binlog_retention_without_binlog" {
  command = plan
  variables {
    mysql_parameters = { bin_log_enabled = false, binlog_retention_days = 7 }
  }
  expect_failures = [aws_paas_service.this]
}

run "galera_on_standalone" {
  command = plan
  variables {
    mysql_parameters = { gcs_fc_single_primary = false }
  }
  expect_failures = [aws_paas_service.this]
}

run "duplicate_engine_option" {
  command = plan
  variables {
    options = { maxConnections = "200" }
  }
  expect_failures = [aws_paas_service.this]
}

run "duplicate_galera_option" {
  command = plan
  variables {
    topology       = "ha"
    galera_options = { gcsFcLimit = "100" }
  }
  expect_failures = [aws_paas_service.this]
}

run "duplicate_snake_case_engine_option" {
  command = plan
  variables {
    options = { max_connections = "200" }
  }
  expect_failures = [aws_paas_service.this]
}

run "duplicate_snake_case_galera_option" {
  command = plan
  variables {
    topology       = "ha"
    galera_options = { gcs_fc_limit = "100" }
  }
  expect_failures = [aws_paas_service.this]
}
