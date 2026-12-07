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
  name               = "catalog-search"
  engine_version     = "8.17"
  instance_type      = "c5.large"
  subnet_ids         = ["subnet-a"]
  security_group_ids = ["sg-test"]
  data_volume        = { type = "gp2", size = 64 }
}

run "standalone_defaults" {
  command = plan

  assert {
    condition = (
      !aws_paas_service.this.high_availability && !aws_paas_service.this.arbitrator_required &&
      local.instance_qty == null && local.vm_count == 1
    )
    error_message = "Standalone must omit instance_qty and disable HA and the arbitrator."
  }

  assert {
    condition = (
      aws_paas_service.this.elasticsearch[0].class == "search" &&
      aws_paas_service.this.elasticsearch[0].version == "8.17" &&
      !aws_paas_service.this.elasticsearch[0].kibana &&
      local.allow_anonymous == null && local.anonymous_role == null
    )
    error_message = "The search service must send the chosen engine version and default Kibana to off."
  }

  assert {
    condition = (
      aws_paas_service.this.root_volume[0].type == "gp2" &&
      aws_paas_service.this.root_volume[0].size == 32 &&
      aws_paas_service.this.data_volume[0].size == 64 &&
      length(aws_paas_service.this.auto_disk_expansion) == 0
    )
    error_message = "The default boot disk is 32 GiB gp2 and automatic growth is off."
  }

  assert {
    condition     = aws_paas_service.this.delete_interfaces_on_destroy
    error_message = "K2-created network interfaces must be deleted by default."
  }
}

run "arbitrator_uses_three_interfaces" {
  command = plan

  variables {
    topology              = "arbitrator"
    subnet_ids            = []
    network_interface_ids = ["eni-1", "eni-2", "eni-3"]
  }

  assert {
    condition = (
      aws_paas_service.this.high_availability && aws_paas_service.this.arbitrator_required &&
      local.instance_qty == null && local.vm_count == 3 &&
      aws_paas_service.this.network_interface_ids == toset(["eni-1", "eni-2", "eni-3"])
    )
    error_message = "Arbitrator topology must use three ENIs and omit instance_qty."
  }

  assert {
    condition     = !aws_paas_service.this.delete_interfaces_on_destroy
    error_message = "Pre-created network interfaces must be retained by default."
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

run "cluster_defaults_to_three_nodes_across_three_subnets" {
  command = plan

  variables {
    topology   = "cluster"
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
      aws_paas_service.this.high_availability && !aws_paas_service.this.arbitrator_required &&
      aws_paas_service.this.instance_qty == 3 && length(aws_paas_service.this.subnet_ids) == 3
    )
    error_message = "The cluster must default to three data nodes across the selected subnets."
  }
}

run "cluster_accepts_nine_nodes" {
  command = plan

  variables {
    topology   = "cluster"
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
    topology              = "cluster"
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

  module {
    source = "./tests/unknown_network"
  }
}

run "disks_and_integrations" {
  command = plan

  variables {
    root_volume         = { type = "io2", size = 64, iops = 400 }
    data_volume         = { type = "io2", size = 128, iops = 1000 }
    auto_disk_expansion = { condition_value = 80, max_size_gb = 256 }
    ssh_key_name        = "search-admin"
    monitoring          = { monitor_by = "fm-cluster-prom", monitoring_labels = { environment = "test" } }
    logging             = { log_to = "fm-cluster-logs", logging_tags = ["search"] }
    options = {
      customOption          = "custom value"
      "cluster.example"     = "value"
      allowAnonymous        = "true"
      actionAutoCreateIndex = "false"
    }
  }

  assert {
    condition = (
      aws_paas_service.this.root_volume[0].iops == 400 && aws_paas_service.this.data_volume[0].iops == 1000 &&
      aws_paas_service.this.auto_disk_expansion[0].enabled &&
      aws_paas_service.this.auto_disk_expansion[0].condition_value == 80 &&
      aws_paas_service.this.auto_disk_expansion[0].max_size_gb == 256 &&
      aws_paas_service.this.ssh_key_name == "search-admin"
    )
    error_message = "The configured disks, expansion settings, and SSH key must be forwarded."
  }

  assert {
    condition = (
      one(aws_paas_service.this.elasticsearch[0].monitoring).monitor_by == "fm-cluster-prom" &&
      one(aws_paas_service.this.elasticsearch[0].monitoring).monitoring_labels["environment"] == "test" &&
      one(aws_paas_service.this.elasticsearch[0].logging).log_to == "fm-cluster-logs" &&
      one(aws_paas_service.this.elasticsearch[0].logging).logging_tags == toset(["search"]) &&
      aws_paas_service.this.elasticsearch[0].options == var.options
    )
    error_message = "Integration IDs, labels, tags, and option keys must be preserved."
  }
}

run "kibana_without_password" {
  command = plan

  variables {
    kibana = {}
  }

  assert {
    condition = (
      aws_paas_service.this.elasticsearch[0].kibana &&
      local.allow_anonymous == null && local.anonymous_role == null
    )
    error_message = "Without a password, Kibana must leave the anonymous access settings to K2."
  }
}

run "kibana_defaults_to_password_required" {
  command = plan

  variables {
    password = "MockSearchPassword123"
    kibana   = {}
  }

  assert {
    condition = (
      aws_paas_service.this.elasticsearch[0].kibana &&
      aws_paas_service.this.elasticsearch[0].allow_anonymous == "false" &&
      local.anonymous_role == null
    )
    error_message = "With a password, the module must default to disabling anonymous access."
  }
}

run "kibana_anonymous_viewer" {
  command = plan

  variables {
    password = "MockSearchPassword123"
    kibana   = { allow_anonymous = true }
  }

  assert {
    condition = (
      aws_paas_service.this.elasticsearch[0].allow_anonymous == "true" &&
      aws_paas_service.this.elasticsearch[0].anonymous_role == "viewer"
    )
    error_message = "The default anonymous role must be viewer."
  }
}

run "kibana_anonymous_editor" {
  command = plan

  variables {
    password = "MockSearchPassword123"
    kibana   = { allow_anonymous = true, anonymous_role = "editor" }
  }

  assert {
    condition = (
      aws_paas_service.this.elasticsearch[0].allow_anonymous == "true" &&
      aws_paas_service.this.elasticsearch[0].anonymous_role == "editor"
    )
    error_message = "The editor role must be forwarded when requested."
  }
}

run "password_without_kibana" {
  command = plan

  variables {
    password = "MockSearchPassword123"
  }

  assert {
    condition = (
      !aws_paas_service.this.elasticsearch[0].kibana &&
      aws_paas_service.this.elasticsearch[0].password == var.password &&
      local.allow_anonymous == null && local.anonymous_role == null
    )
    error_message = "Elasticsearch can use a password with Kibana disabled."
  }
}

run "service_outputs" {
  command = apply

  override_resource {
    target = aws_paas_service.this
    values = {
      id                              = "fm-cluster-test"
      vpc_id                          = "vpc-test"
      status                          = "ACTIVE"
      auto_created_security_group_ids = ["sg-service"]
      endpoints = [
        { name = "elasticsearch", addresses = ["10.0.0.10:9200"] },
        { name = "elasticsearch", addresses = ["10.0.0.11:9200"] },
        { name = "kibana", addresses = ["10.0.0.10:5601"] },
      ]
      instances = [{
        instance_id  = "i-search"
        interface_id = "eni-search"
        role         = "master"
        private_ip   = "10.0.0.10"
        status       = "ACTIVE"
      }]
    }
  }

  assert {
    condition = (
      output.service_id == "fm-cluster-test" && output.name == "catalog-search" &&
      output.vpc_id == "vpc-test" && output.status == "ACTIVE" &&
      output.auto_created_security_group_ids == toset(["sg-service"])
    )
    error_message = "The module must expose the service identity and network information reported by K2."
  }

  assert {
    condition = (
      output.endpoints["elasticsearch"] == toset(["10.0.0.10:9200", "10.0.0.11:9200"]) &&
      output.endpoints["kibana"] == toset(["10.0.0.10:5601"]) &&
      output.instances["i-search"] == {
        instance_id  = "i-search"
        interface_id = "eni-search"
        role         = "master"
        private_ip   = "10.0.0.10"
        status       = "ACTIVE"
      }
    )
    error_message = "Endpoints must be grouped by name and instances keyed by VM ID."
  }
}
