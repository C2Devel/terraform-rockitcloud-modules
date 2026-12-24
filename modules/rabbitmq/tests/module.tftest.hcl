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

run "standalone_defaults" {
  command = plan

  assert {
    condition = (
      !aws_paas_service.this.high_availability && local.node_count == 1 &&
      aws_paas_service.this.delete_interfaces_on_destroy
    )
    error_message = "A single subnet must default to one node and deletion of K2-created interfaces."
  }

  assert {
    condition = (
      aws_paas_service.this.rabbitmq[0].class == "message_broker" &&
      aws_paas_service.this.rabbitmq[0].version == "4.2" &&
      aws_paas_service.this.rabbitmq[0].password == var.password &&
      length(aws_paas_service.this.rabbitmq[0].monitoring) == 0 &&
      length(aws_paas_service.this.rabbitmq[0].logging) == 0
    )
    error_message = "A standalone broker must use the requested RabbitMQ version and admin password."
  }

  assert {
    condition = (
      aws_paas_service.this.root_volume[0].type == "gp2" &&
      aws_paas_service.this.root_volume[0].size == 32 &&
      length(aws_paas_service.this.auto_disk_expansion) == 0
    )
    error_message = "The boot disk defaults to 32 GiB gp2 and auto expansion is off."
  }
}

run "single_node_from_interface" {
  command = plan

  variables {
    subnet_ids            = []
    network_interface_ids = ["eni-1"]
  }

  assert {
    condition = (
      !aws_paas_service.this.high_availability && local.node_count == 1 &&
      !aws_paas_service.this.delete_interfaces_on_destroy &&
      aws_paas_service.this.network_interface_ids == toset(["eni-1"])
    )
    error_message = "One ENI must select a single node and be retained by default."
  }
}

run "preserve_automatically_created_interfaces_when_requested" {
  command = plan

  variables {
    delete_interfaces_on_destroy = false
  }

  assert {
    condition     = !aws_paas_service.this.delete_interfaces_on_destroy
    error_message = "Explicit false must retain K2-created interfaces."
  }
}

run "delete_pre_created_interfaces_when_requested" {
  command = plan

  variables {
    subnet_ids                   = []
    network_interface_ids        = ["eni-1"]
    delete_interfaces_on_destroy = true
  }

  assert {
    condition     = aws_paas_service.this.delete_interfaces_on_destroy
    error_message = "Explicit true must delete pre-created interfaces."
  }
}

run "three_nodes_across_three_subnets" {
  command = plan

  variables {
    node_count = 3
    subnet_ids = ["subnet-a", "subnet-b", "subnet-c"]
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
      aws_paas_service.this.high_availability &&
      aws_paas_service.this.instance_qty == 3 && length(aws_paas_service.this.subnet_ids) == 3
    )
    error_message = "Three nodes must enable HA across the three selected subnets."
  }
}

run "cluster_accepts_four_nodes" {
  command = plan

  variables {
    node_count = 4
  }

  assert {
    condition     = aws_paas_service.this.instance_qty == 4
    error_message = "The cluster must support four nodes."
  }
}

run "cluster_accepts_nine_nodes" {
  command = plan

  variables {
    node_count = 9
  }

  assert {
    condition     = aws_paas_service.this.instance_qty == 9
    error_message = "The cluster must support nine nodes."
  }
}

run "cluster_infers_node_count_from_balanced_interfaces" {
  command = plan

  variables {
    subnet_ids            = []
    network_interface_ids = ["eni-1", "eni-2", "eni-3", "eni-4", "eni-5"]
  }

  override_data {
    target = data.aws_network_interface.selected[2]
    values = { availability_zone = "zone-b", vpc_id = "vpc-test" }
  }

  override_data {
    target = data.aws_network_interface.selected[3]
    values = { availability_zone = "zone-b", vpc_id = "vpc-test" }
  }

  override_data {
    target = data.aws_network_interface.selected[4]
    values = { availability_zone = "zone-c", vpc_id = "vpc-test" }
  }

  assert {
    condition     = aws_paas_service.this.instance_qty == 5 && length(aws_paas_service.this.network_interface_ids) == 5
    error_message = "A 2/2/1 ENI distribution must be accepted and used to infer five nodes."
  }
}

run "unknown_network_ids" {
  command = plan
  providers = {
    aws = aws
  }

  module {
    source = "./tests/unknown_network"
  }
}

run "disks_and_integrations" {
  command = plan

  variables {
    root_volume                  = { type = "io2", size = 64, iops = 400 }
    data_volume                  = { type = "io2", size = 128, iops = 1000 }
    auto_disk_expansion          = true
    auto_disk_expansion_settings = { condition_value = 80, max_size_gb = 256 }
    ssh_key_name                 = "broker-admin"
    monitoring                   = "enabled"
    monitoring_settings          = { monitor_by = "fm-cluster-prom", monitoring_labels = { environment = "test" } }
    logging                      = "enabled"
    logging_settings             = { log_to = "fm-cluster-logs", logging_tags = ["orders"] }
    options = {
      heartbeat               = "75"
      consumer_timeout        = "1200000"
      "management.rates_mode" = "none"
    }
  }

  assert {
    condition = (
      aws_paas_service.this.root_volume[0].iops == 400 && aws_paas_service.this.data_volume[0].iops == 1000 &&
      aws_paas_service.this.auto_disk_expansion[0].enabled &&
      aws_paas_service.this.auto_disk_expansion[0].condition_value == 80 &&
      aws_paas_service.this.auto_disk_expansion[0].max_size_gb == 256 &&
      aws_paas_service.this.ssh_key_name == "broker-admin"
    )
    error_message = "The configured disks, expansion settings, and SSH key must be forwarded."
  }

  assert {
    condition = (
      one(aws_paas_service.this.rabbitmq[0].monitoring).monitor_by == "fm-cluster-prom" &&
      one(aws_paas_service.this.rabbitmq[0].monitoring).monitoring_labels["environment"] == "test" &&
      one(aws_paas_service.this.rabbitmq[0].logging).log_to == "fm-cluster-logs" &&
      one(aws_paas_service.this.rabbitmq[0].logging).logging_tags == toset(["orders"]) &&
      aws_paas_service.this.rabbitmq[0].options == var.options
    )
    error_message = "Integration IDs, labels, tags, and option keys must be preserved."
  }
}

run "disabled_monitoring_keeps_logging_enabled" {
  command = plan

  variables {
    monitoring          = "disabled"
    monitoring_settings = { monitor_by = "fm-cluster-prom" }
    logging             = "enabled"
    logging_settings    = { log_to = "fm-cluster-logs" }
  }

  assert {
    condition = (
      length(aws_paas_service.this.rabbitmq[0].monitoring) == 0 &&
      one(aws_paas_service.this.rabbitmq[0].logging).log_to == "fm-cluster-logs"
    )
    error_message = "Disabling monitoring must retain the independently enabled logging integration."
  }
}

run "omitted_logging_ignores_saved_settings" {
  command = plan

  variables {
    monitoring          = "enabled"
    monitoring_settings = { monitor_by = "fm-cluster-prom" }
    logging_settings    = { log_to = "fm-cluster-logs" }
  }

  assert {
    condition = (
      one(aws_paas_service.this.rabbitmq[0].monitoring).monitor_by == "fm-cluster-prom" &&
      length(aws_paas_service.this.rabbitmq[0].logging) == 0
    )
    error_message = "An omitted logging switch must leave logging disabled even when receiver settings are saved."
  }
}

run "accepts_utf8_byte_limits" {
  command = plan

  variables {
    password = join("", [for i in range(16) : "я"])
    logging  = "enabled"
    logging_settings = {
      log_to       = "fm-cluster-logs"
      logging_tags = [join("", [for i in range(128) : "я"])]
    }
  }

  assert {
    condition = (
      aws_paas_service.this.rabbitmq[0].password == var.password &&
      one(aws_paas_service.this.rabbitmq[0].logging).logging_tags == var.logging_settings.logging_tags
    )
    error_message = "A 32-byte password and a 256-byte logging tag must reach the provider intact."
  }
}

run "service_outputs" {
  command = apply

  variables {
    subnet_ids            = []
    network_interface_ids = ["eni-broker"]
  }

  override_resource {
    target = aws_paas_service.this
    values = {
      id                              = "fm-cluster-test"
      vpc_id                          = "vpc-test"
      status                          = "ACTIVE"
      auto_created_security_group_ids = ["sg-service"]
      endpoints = [
        { name = "amqp", addresses = ["10.0.0.10:5672"] },
        { name = "amqp", addresses = ["10.0.0.11:5672"] },
        { name = "management", addresses = ["10.0.0.10:15672"] },
      ]
      instances = [{
        instance_id  = "i-broker"
        interface_id = "eni-broker"
        role         = "master"
        private_ip   = "10.0.0.10"
        status       = "ACTIVE"
      }]
    }
  }

  assert {
    condition = (
      output.service_id == "fm-cluster-test" && output.name == "orders-rmq" &&
      output.vpc_id == "vpc-test" && output.status == "ACTIVE" &&
      output.auto_created_security_group_ids == toset(["sg-service"])
    )
    error_message = "The module must expose the service identity and network information reported by K2."
  }

  assert {
    condition = (
      output.endpoints["amqp"] == toset(["10.0.0.10:5672", "10.0.0.11:5672"]) &&
      output.endpoints["management"] == toset(["10.0.0.10:15672"]) &&
      output.instances["i-broker"] == {
        instance_id  = "i-broker"
        interface_id = "eni-broker"
        role         = "master"
        private_ip   = "10.0.0.10"
        status       = "ACTIVE"
      }
    )
    error_message = "Endpoints must be grouped by name and instances keyed by VM ID."
  }
}
