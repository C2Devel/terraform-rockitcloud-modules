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
  name                  = "prom-platform"
  instance_type         = "c5.large"
  network_interface_ids = ["eni-1"]
  security_group_ids    = ["sg-test"]
  data_volume           = { size = 64 }
}

run "service_inventory" {
  command = apply

  override_resource {
    target = aws_paas_service.this
    values = {
      id                              = "fm-cluster-test"
      status                          = "READY"
      vpc_id                          = "vpc-test"
      environment_version             = "paas_v4_0"
      supported_features              = ["common:auto_disk_expansion"]
      auto_created_security_group_ids = ["sg-k2"]
      endpoints = [
        { name = "Prometheus", addresses = ["http://prom:9090"] },
        { name = "Prometheus", addresses = ["http://prom:9090", "10.0.0.8:9090"] },
        { name = "PROMETHEUS", addresses = ["prom.internal:9090", " "] },
        { name = "Grafana", addresses = ["grafana:3000"] },
        { name = "Other", addresses = [] }
      ]
      instances = [{
        instance_id  = "i-test"
        interface_id = "eni-1"
        role         = "node"
        private_ip   = "10.0.0.8"
        status       = "READY"
        endpoints = [
          { name = "AlertManager", address = "10.0.0.8:9093" },
          { name = "prometheus", address = "10.0.0.8:9090" },
          { name = " Prometheus ", address = "http://vm:9090" },
          { name = "Other", address = "unrelated:9090" }
        ]
      }]
    }
  }

  assert {
    condition = (
      output.service_id == "fm-cluster-test" && output.name == "prom-platform" &&
      output.vpc_id == "vpc-test" && output.status == "READY" &&
      output.environment_version == "paas_v4_0" &&
      contains(output.supported_features, "common:auto_disk_expansion") &&
      output.auto_created_security_group_ids == toset(["sg-k2"])
    )
    error_message = "The inventory must preserve K2 service metadata and distinguish generated security groups."
  }

  assert {
    condition = (
      output.instances["i-test"].interface_id == "eni-1" &&
      output.instances["i-test"].private_ip == "10.0.0.8" &&
      length(output.instances["i-test"].endpoints) == 4 &&
      contains(output.instances["i-test"].endpoints[*].address, "10.0.0.8:9093") &&
      !contains(keys(output.endpoints), "AlertManager") &&
      output.endpoints["Prometheus"] == toset(["http://prom:9090", "10.0.0.8:9090"]) &&
      output.endpoints["PROMETHEUS"] == toset(["prom.internal:9090", " "]) &&
      output.endpoints["Grafana"] == toset(["grafana:3000"]) &&
      length(output.endpoints["Other"]) == 0
    )
    error_message = "Keep VM endpoints separate and merge service addresses with identical names."
  }

  assert {
    condition = (
      output.prometheus_endpoints == tolist(["10.0.0.8:9090", "http://prom:9090", "http://vm:9090", "prom.internal:9090"]) &&
      output.alertmanager_endpoints == tolist(["10.0.0.8:9093"]) &&
      output.grafana_endpoints == tolist(["grafana:3000"])
    )
    error_message = "Merge service and VM addresses by component, ignoring case, blanks and duplicates."
  }
}

run "same_eni_preserves_client_endpoints" {
  command = plan

  assert {
    condition = (
      output.prometheus_endpoints == run.service_inventory.prometheus_endpoints &&
      output.alertmanager_endpoints == run.service_inventory.alertmanager_endpoints &&
      output.grafana_endpoints == run.service_inventory.grafana_endpoints
    )
    error_message = "Planning with the same ENI must preserve all client addresses."
  }
}

run "reject_changed_eni" {
  command = plan

  variables {
    network_interface_ids = ["eni-2"]
  }

  expect_failures = [aws_paas_service.this]
}
