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

run "single_combined_broker" {
  command = plan

  assert {
    condition = (
      local.broker_count == 1 &&
      !aws_paas_service.this.high_availability &&
      one(aws_paas_service.this.additional_roles) == "coordinator" &&
      length(aws_paas_service.this.coordinator) == 0 &&
      aws_paas_service.this.delete_interfaces_on_destroy
    )
    error_message = "A single combined node must use its coordinator role and K2-managed interfaces."
  }

  assert {
    condition = (
      one(aws_paas_service.this.kafka).class == "message_broker" &&
      one(aws_paas_service.this.kafka).version == "3.7.0" &&
      length(one(aws_paas_service.this.kafka).monitoring) == 0 &&
      length(one(aws_paas_service.this.kafka).logging) == 0 &&
      length(aws_paas_service.this.auto_disk_expansion) == 0 &&
      one(aws_paas_service.this.root_volume).type == "gp2" &&
      one(aws_paas_service.this.root_volume).size == 32
    )
    error_message = "The Kafka class, version, root disk and feature defaults must be configured."
  }
}

run "three_combined_brokers" {
  command = plan

  variables {
    broker_count = 3
    subnet_ids   = ["subnet-a", "subnet-b", "subnet-c"]
  }

  override_data {
    target = data.aws_subnet.selected[1]
    values = { availability_zone = "zone-b", vpc_id = "vpc-test" }
  }

  override_data {
    target = data.aws_subnet.selected[2]
    values = { availability_zone = "zone-c", vpc_id = "vpc-test" }
  }

  assert {
    condition = (
      aws_paas_service.this.high_availability && aws_paas_service.this.instance_qty == 3 &&
      one(aws_paas_service.this.additional_roles) == "coordinator"
    )
    error_message = "Three combined brokers require HA and three VMs."
  }
}

run "four_combined_brokers_inferred_from_enis" {
  command = plan

  variables {
    subnet_ids            = []
    network_interface_ids = [for index in range(4) : "eni-${index}"]
  }

  assert {
    condition     = aws_paas_service.this.instance_qty == 4 && !aws_paas_service.this.delete_interfaces_on_destroy
    error_message = "Four ENIs must select four combined brokers and be preserved by default."
  }
}

run "nine_combined_brokers" {
  command = plan

  variables {
    broker_count = 9
  }

  assert {
    condition     = aws_paas_service.this.instance_qty == 9
    error_message = "The largest combined cluster has nine VMs."
  }
}

run "three_brokers_with_dedicated_coordinators" {
  command = plan

  variables {
    topology    = "dedicated"
    coordinator = { instance_type = "c5.xlarge", data_volume = { type = "gp2", size = 32 } }
  }

  assert {
    condition = (
      aws_paas_service.this.high_availability &&
      aws_paas_service.this.instance_qty == 6 &&
      aws_paas_service.this.additional_roles == null &&
      one(aws_paas_service.this.coordinator).instance_type == "c5.xlarge" &&
      one(aws_paas_service.this.coordinator).root_volume_type == "gp2" &&
      one(aws_paas_service.this.coordinator).root_volume_size == 32 &&
      one(aws_paas_service.this.coordinator).data_volume_type == "gp2" &&
      one(aws_paas_service.this.coordinator).data_volume_size == 32
    )
    error_message = "Dedicated topology must default to three brokers and three coordinators with independent disk settings."
  }
}

run "five_brokers_and_coordinators_inferred_from_balanced_enis" {
  command = plan

  variables {
    topology                     = "dedicated"
    coordinator                  = { instance_type = "c5.large", data_volume = { type = "gp2", size = 8 } }
    subnet_ids                   = []
    network_interface_ids        = [for index in range(8) : "eni-${index}"]
    delete_interfaces_on_destroy = true
  }

  override_data {
    target = data.aws_network_interface.selected[3]
    values = { availability_zone = "zone-b", vpc_id = "vpc-test" }
  }

  override_data {
    target = data.aws_network_interface.selected[4]
    values = { availability_zone = "zone-b", vpc_id = "vpc-test" }
  }

  override_data {
    target = data.aws_network_interface.selected[5]
    values = { availability_zone = "zone-b", vpc_id = "vpc-test" }
  }

  override_data {
    target = data.aws_network_interface.selected[6]
    values = { availability_zone = "zone-c", vpc_id = "vpc-test" }
  }

  override_data {
    target = data.aws_network_interface.selected[7]
    values = { availability_zone = "zone-c", vpc_id = "vpc-test" }
  }

  assert {
    condition = (
      local.broker_count == 5 && aws_paas_service.this.instance_qty == 8 &&
      aws_paas_service.this.delete_interfaces_on_destroy
    )
    error_message = "Eight ENIs across three zones with a 3/3/2 split must select five brokers and three coordinators."
  }
}

run "nine_brokers_and_dedicated_coordinators" {
  command = plan

  variables {
    topology     = "dedicated"
    broker_count = 9
    data_volume  = { type = "gp2", size = 24 }
    coordinator = {
      instance_type = "c5.xlarge"
      data_volume   = { type = "io2", size = 8, iops = 400 }
      root_volume   = { type = "io2", size = 32, iops = 1000 }
    }
  }

  assert {
    condition = (
      aws_paas_service.this.instance_qty == 12 &&
      one(aws_paas_service.this.data_volume).size == 24 &&
      one(aws_paas_service.this.coordinator).data_volume_iops == 400 &&
      one(aws_paas_service.this.coordinator).root_volume_type == "io2" &&
      one(aws_paas_service.this.coordinator).root_volume_iops == 1000
    )
    error_message = "The largest dedicated cluster has twelve VMs and independent volume settings."
  }
}

run "integrations_and_expansion" {
  command = plan

  variables {
    data_volume         = { type = "io2", size = 64, iops = 1000 }
    ssh_key_name        = "test-key"
    auto_disk_expansion = true
    monitoring          = "enabled"
    monitoring_settings = { monitor_by = "fm-prometheus", monitoring_labels = { app_name = "orders" } }
    logging             = "enabled"
    logging_settings    = { log_to = "fm-elk", logging_tags = ["orders"] }
    options = {
      "log.retention.hours"       = "200"
      "auto.create.topics.enable" = "true"
      "compression.type"          = "gzip"
    }
  }

  assert {
    condition = (
      one(aws_paas_service.this.auto_disk_expansion).enabled &&
      one(aws_paas_service.this.auto_disk_expansion).condition_value == 80 &&
      one(aws_paas_service.this.auto_disk_expansion).max_size_gb == 80 &&
      one(aws_paas_service.this.data_volume).iops == 1000 &&
      aws_paas_service.this.ssh_key_name == "test-key"
    )
    error_message = "The default growth step, disk IOPS and SSH key must reach the provider."
  }

  assert {
    condition = (
      one(one(aws_paas_service.this.kafka).monitoring).monitor_by == "fm-prometheus" &&
      one(one(aws_paas_service.this.kafka).monitoring).monitoring_labels["app_name"] == "orders" &&
      one(one(aws_paas_service.this.kafka).logging).log_to == "fm-elk" &&
      one(one(aws_paas_service.this.kafka).logging).logging_tags == toset(["orders"]) &&
      one(aws_paas_service.this.kafka).options == var.options
    )
    error_message = "The receiver settings and unchanged Kafka option keys must reach the provider."
  }
}

run "io2_iops_boundaries" {
  command = plan

  variables {
    topology    = "dedicated"
    root_volume = { type = "io2", size = 32, iops = 100 }
    data_volume = { type = "io2", size = 1000, iops = 50000 }
    coordinator = {
      instance_type = "c5.large"
      data_volume   = { type = "io2", size = 16, iops = 800 }
    }
  }

  assert {
    condition = (
      one(aws_paas_service.this.root_volume).iops == 100 &&
      one(aws_paas_service.this.data_volume).iops == 50000 &&
      one(aws_paas_service.this.coordinator).data_volume_iops == 800
    )
    error_message = "The minimum, absolute maximum and K03 coordinator limit must reach the provider."
  }
}

run "explicit_expansion_settings" {
  command = plan

  variables {
    auto_disk_expansion          = true
    auto_disk_expansion_settings = { condition_value = 90, max_size_gb = 128 }
  }

  assert {
    condition = (
      one(aws_paas_service.this.auto_disk_expansion).condition_value == 90 &&
      one(aws_paas_service.this.auto_disk_expansion).max_size_gb == 128
    )
    error_message = "Explicit expansion settings must override the defaults."
  }
}

run "network_ids_known_after_apply" {
  command = plan

  module {
    source = "./tests/unknown_network"
  }
}
