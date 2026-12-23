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

run "subnet_defaults" {
  command = plan

  assert {
    condition = (
      !aws_paas_service.this.high_availability &&
      aws_paas_service.this.prometheus[0].class == "monitoring" &&
      !aws_paas_service.this.prometheus[0].remote_write_receiver &&
      aws_paas_service.this.subnet_ids == toset(["subnet-a"]) &&
      aws_paas_service.this.security_group_ids == toset(["sg-test"]) &&
      aws_paas_service.this.delete_interfaces_on_destroy
    )
    error_message = "Use one non-HA Prometheus service with a K2-managed ENI and incoming Remote Write disabled."
  }

  assert {
    condition = (
      aws_paas_service.this.root_volume[0].type == "gp2" &&
      aws_paas_service.this.root_volume[0].size == 32 &&
      aws_paas_service.this.data_volume[0].type == "gp2" &&
      output.data_volume_size_gb == 64 &&
      length(aws_paas_service.this.auto_disk_expansion) == 0 &&
      output.auto_disk_expansion_status == null
    )
    error_message = "Both volumes must default to gp2 with automatic growth disabled."
  }
}

run "existing_eni_io2_remote_write" {
  command = plan

  variables {
    name                  = "prom-1.ops"
    vpc_id                = "vpc-test"
    subnet_ids            = []
    network_interface_ids = ["eni-1"]
    ssh_key_name          = "test-key"
    root_volume           = { type = "io2", size = 48, iops = 500 }
    data_volume           = { type = "io2", size = 64, iops = 1000 }
    remote_write_receiver = true
    auto_disk_expansion   = { max_size_gb = 128, condition_value = 70 }
  }

  assert {
    condition = (
      aws_paas_service.this.network_interface_ids == toset(["eni-1"]) &&
      !aws_paas_service.this.delete_interfaces_on_destroy &&
      aws_paas_service.this.ssh_key_name == "test-key" &&
      aws_paas_service.this.prometheus[0].remote_write_receiver
    )
    error_message = "Retain the supplied ENI and pass through the SSH key and Remote Write setting."
  }

  assert {
    condition = (
      aws_paas_service.this.root_volume[0].type == "io2" &&
      aws_paas_service.this.root_volume[0].iops == 500 &&
      aws_paas_service.this.data_volume[0].type == "io2" &&
      aws_paas_service.this.data_volume[0].iops == 1000 &&
      aws_paas_service.this.auto_disk_expansion[0].enabled &&
      aws_paas_service.this.auto_disk_expansion[0].condition_value == 70 &&
      aws_paas_service.this.auto_disk_expansion[0].max_size_gb == 128
    )
    error_message = "Pass through both IOPS values and enable growth at the lower threshold."
  }
}

run "retain_generated_eni_and_use_upper_threshold" {
  command = plan

  variables {
    delete_interfaces_on_destroy = false
    auto_disk_expansion          = { max_size_gb = 128, condition_value = 90 }
  }

  assert {
    condition     = !aws_paas_service.this.delete_interfaces_on_destroy && aws_paas_service.this.auto_disk_expansion[0].condition_value == 90
    error_message = "Honor the explicit retention flag and the upper threshold."
  }
}

run "explicitly_delete_supplied_eni" {
  command = plan

  variables {
    subnet_ids                   = []
    network_interface_ids        = ["eni-1"]
    delete_interfaces_on_destroy = true
  }

  assert {
    condition     = aws_paas_service.this.delete_interfaces_on_destroy
    error_message = "Pass through explicit permission to delete the ENI."
  }
}

run "unknown_network_ids" {
  command = plan

  module {
    source = "./tests/unknown_network"
  }
}

run "no_published_component_addresses" {
  command = apply

  variables {
    data_volume           = { size = 40 }
    auto_disk_expansion   = { max_size_gb = 80, condition_value = 70 }
    remote_write_receiver = true
  }

  override_resource {
    target = aws_paas_service.this
    values = {
      endpoints = []
      instances = [{
        instance_id = "i-test"
        private_ip  = "10.0.0.8"
        endpoints   = []
      }]
    }
  }

  assert {
    condition = (
      aws_paas_service.this.prometheus[0].remote_write_receiver &&
      aws_paas_service.this.auto_disk_expansion[0].enabled &&
      output.data_volume_size_gb == 40
    )
    error_message = "Start with an active growth policy and Remote Write receiver."
  }

  assert {
    condition = (
      length(output.endpoints) == 0 &&
      length(output.prometheus_endpoints) == 0 &&
      length(output.alertmanager_endpoints) == 0 &&
      length(output.grafana_endpoints) == 0
    )
    error_message = "Do not synthesize unpublished component addresses from the VM IP."
  }
}

run "disable_receiver_and_keep_expanded_volume" {
  command = plan

  variables {
    data_volume           = { size = 48 }
    auto_disk_expansion   = null
    remote_write_receiver = false
  }

  assert {
    condition = (
      output.data_volume_size_gb == 48 &&
      output.auto_disk_expansion_status == null &&
      length(aws_paas_service.this.auto_disk_expansion) == 0 &&
      !aws_paas_service.this.prometheus[0].remote_write_receiver &&
      aws_paas_service.this.delete_interfaces_on_destroy
    )
    error_message = "Keep the reconciled data volume size and subnet ENI policy when disabling growth and Remote Write."
  }
}
