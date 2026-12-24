mock_provider "aws" {
  mock_data "aws_subnet" {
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

run "enable_expansion_with_defaults" {
  command = apply

  variables {
    auto_disk_expansion = true
  }

  assert {
    condition = (
      one(aws_paas_service.this.auto_disk_expansion).enabled &&
      one(aws_paas_service.this.auto_disk_expansion).condition_value == 80 &&
      one(aws_paas_service.this.auto_disk_expansion).max_size_gb == 80
    )
    error_message = "Enabling expansion on a 64 GiB volume must work with just the switch."
  }
}

run "change_settings_while_expansion_is_enabled" {
  command = apply

  variables {
    auto_disk_expansion          = true
    auto_disk_expansion_settings = { condition_value = 70, max_size_gb = 112 }
  }

  assert {
    condition = (
      output.service_id == run.enable_expansion_with_defaults.service_id &&
      one(aws_paas_service.this.auto_disk_expansion).enabled &&
      one(aws_paas_service.this.auto_disk_expansion).condition_value == 70 &&
      one(aws_paas_service.this.auto_disk_expansion).max_size_gb == 112
    )
    error_message = "Changing the threshold and maximum must keep expansion enabled on the same broker."
  }
}

run "disable_expansion_on_existing_broker" {
  command = apply

  variables {
    auto_disk_expansion          = false
    auto_disk_expansion_settings = { condition_value = 75, max_size_gb = 256 }
  }

  assert {
    condition = (
      length(aws_paas_service.this.auto_disk_expansion) == 0 &&
      output.service_id == run.enable_expansion_with_defaults.service_id
    )
    error_message = "Switching expansion off must remove the expansion block from the existing broker even when settings are supplied."
  }
}

run "reenable_expansion_on_existing_broker" {
  command = apply

  variables {
    auto_disk_expansion          = true
    auto_disk_expansion_settings = { condition_value = 75, max_size_gb = 256 }
  }

  assert {
    condition = (
      output.service_id == run.enable_expansion_with_defaults.service_id &&
      one(aws_paas_service.this.auto_disk_expansion).enabled &&
      one(aws_paas_service.this.auto_disk_expansion).condition_value == 75 &&
      one(aws_paas_service.this.auto_disk_expansion).max_size_gb == 256
    )
    error_message = "Switching expansion on again must use the requested settings on the same broker."
  }
}
