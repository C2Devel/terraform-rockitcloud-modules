mock_provider "aws" {
  mock_data "aws_network_interface" {
    defaults = { vpc_id = "vpc-test" }
  }
  mock_data "aws_security_group" {
    defaults = { vpc_id = "vpc-test" }
  }
}

variables {
  name                  = "prom-eni"
  instance_type         = "c5gl20.2large"
  network_interface_ids = ["eni-test"]
  security_group_ids    = ["sg-test"]
  root_volume           = { type = "io2", size = 48, iops = 500 }
  data_volume           = { type = "io2", size = 64, iops = 1000 }
  auto_disk_expansion   = { max_size_gb = 128, condition_value = 90 }
  remote_write_receiver = true
}

# K2 reported each component on both the service and its single VM.
run "existing_eni_with_receiver" {
  command = apply

  override_resource {
    target = aws_paas_service.this
    values = {
      id = "fm-cluster-test"
      endpoints = [
        { name = "Prometheus", addresses = ["10.0.0.9:9090"] },
        { name = "Alertmanager", addresses = ["10.0.0.9:9093"] },
        { name = "Grafana", addresses = ["10.0.0.9:3000"] }
      ]
      instances = [{
        instance_id  = "i-test"
        interface_id = "eni-test"
        private_ip   = "10.0.0.9"
        endpoints = [
          { name = "Prometheus", address = "10.0.0.9:9090" },
          { name = "Alertmanager", address = "10.0.0.9:9093" },
          { name = "Grafana", address = "10.0.0.9:3000" }
        ]
      }]
    }
  }

  assert {
    condition = (
      output.prometheus_endpoints == tolist(["10.0.0.9:9090"]) &&
      output.alertmanager_endpoints == tolist(["10.0.0.9:9093"]) &&
      output.grafana_endpoints == tolist(["10.0.0.9:3000"]) &&
      !aws_paas_service.this.delete_interfaces_on_destroy
    )
    error_message = "Publish each address once and retain the supplied ENI by default."
  }
}

run "change_data_iops_and_growth_threshold" {
  command = plan

  variables {
    data_volume                  = { type = "io2", size = 64, iops = 1500 }
    auto_disk_expansion          = { max_size_gb = 128, condition_value = 80 }
    delete_interfaces_on_destroy = false
  }

  assert {
    condition = (
      output.service_id == run.existing_eni_with_receiver.service_id &&
      !aws_paas_service.this.delete_interfaces_on_destroy &&
      aws_paas_service.this.network_interface_ids == toset(["eni-test"]) &&
      aws_paas_service.this.prometheus[0].remote_write_receiver &&
      aws_paas_service.this.root_volume[0].iops == 500 &&
      aws_paas_service.this.data_volume[0].iops == 1500 &&
      output.data_volume_size_gb == 64 &&
      aws_paas_service.this.auto_disk_expansion[0].condition_value == 80 &&
      aws_paas_service.this.auto_disk_expansion[0].max_size_gb == 128
    )
    error_message = "Changing data IOPS and the threshold must retain the boot disk settings, receiver and ENI."
  }
}
