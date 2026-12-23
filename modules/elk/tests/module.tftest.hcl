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
  name               = "platform-logs"
  engine_version     = "8.17"
  instance_type      = "c5.large"
  subnet_ids         = ["subnet-a"]
  security_group_ids = ["sg-test"]
  data_volume        = { size = 64 }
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
      aws_paas_service.this.elk[0].class == "logging" &&
      aws_paas_service.this.elk[0].version == "8.17" &&
      length(aws_paas_service.this.elk[0].monitoring) == 0 &&
      local.allow_anonymous == null && local.anonymous_role == null
    )
    error_message = "ELK must use the logging class and omit monitoring and anonymous settings by default."
  }

  assert {
    condition = (
      aws_paas_service.this.root_volume[0].type == "gp2" &&
      aws_paas_service.this.root_volume[0].size == 32 &&
      aws_paas_service.this.data_volume[0].type == "gp2" && aws_paas_service.this.data_volume[0].size == 64 &&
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
    options = {
      customOption          = "custom value"
      "cluster.example"     = "value"
      "search.max_buckets"  = "32768"
      actionAutoCreateIndex = "false"
    }
  }

  assert {
    condition = (
      aws_paas_service.this.root_volume[0].type == "io2" && aws_paas_service.this.data_volume[0].type == "io2" &&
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
      one(aws_paas_service.this.elk[0].monitoring).monitor_by == "fm-cluster-prom" &&
      one(aws_paas_service.this.elk[0].monitoring).monitoring_labels["environment"] == "test" &&
      aws_paas_service.this.elk[0].options == var.options
    )
    error_message = "Integration IDs, labels, and option keys must be preserved."
  }
}

run "kibana_defaults_to_password_required" {
  command = plan

  variables {
    password = "MockElkPassword123"
  }

  assert {
    condition = (
      aws_paas_service.this.elk[0].password == var.password &&
      aws_paas_service.this.elk[0].allow_anonymous == "false" &&
      local.anonymous_role == null
    )
    error_message = "With a password, the module must default to disabling anonymous access."
  }
}

run "kibana_anonymous_viewer" {
  command = plan

  variables {
    password        = "MockElkPassword123"
    allow_anonymous = true
  }

  assert {
    condition = (
      aws_paas_service.this.elk[0].allow_anonymous == "true" &&
      one(aws_paas_service.this.elk[0].anonymous_role) == "viewer"
    )
    error_message = "The default anonymous role must be viewer."
  }
}

run "kibana_anonymous_editor" {
  command = plan

  variables {
    password        = "MockElkPassword123"
    allow_anonymous = true
    anonymous_role  = "editor"
  }

  assert {
    condition = (
      aws_paas_service.this.elk[0].allow_anonymous == "true" &&
      one(aws_paas_service.this.elk[0].anonymous_role) == "editor"
    )
    error_message = "The editor role must be forwarded when requested."
  }
}

run "four_masters_minimum_password" {
  command = plan
  variables {
    topology            = "cluster"
    node_count          = 4
    password            = "1234567^"
    allow_anonymous     = false
    auto_disk_expansion = { condition_value = 70, max_size_gb = 128 }
  }
  assert {
    condition     = aws_paas_service.this.instance_qty == 4 && aws_paas_service.this.elk[0].allow_anonymous == "false"
    error_message = "Four masters and explicit password authentication must be supported."
  }
}

run "maximum_password" {
  command = plan
  variables {
    password            = join("", [for i in range(128) : "a"])
    auto_disk_expansion = { condition_value = 90, max_size_gb = 128 }
  }
  assert {
    condition     = length(aws_paas_service.this.elk[0].password) == 128
    error_message = "The maximum password length must be accepted."
  }
}

run "cluster_explicit_count_matches_existing_interfaces" {
  command = plan

  variables {
    topology              = "cluster"
    node_count            = 3
    subnet_ids            = []
    network_interface_ids = ["eni-1", "eni-2", "eni-3"]
  }

  assert {
    condition = (
      aws_paas_service.this.instance_qty == 3 &&
      aws_paas_service.this.high_availability &&
      !aws_paas_service.this.arbitrator_required &&
      !aws_paas_service.this.delete_interfaces_on_destroy
    )
    error_message = "Three ENIs for a cluster must provision three masters and preserve the interfaces."
  }
}

run "service_outputs" {
  command = apply
  variables {
    topology              = "arbitrator"
    subnet_ids            = []
    network_interface_ids = ["eni-1", "eni-2", "eni-3"]
  }

  override_resource {
    target = aws_paas_service.this
    values = {
      id                              = "fm-cluster-test"
      vpc_id                          = "vpc-test"
      status                          = "READY"
      auto_created_security_group_ids = ["sg-service"]
      endpoints = [
        { name = "ElasticSearch", addresses = ["10.0.0.11:9200", "http://10.0.0.12:9200"] },
        { name = "ElasticSearch", addresses = ["10.0.0.10:9200"] },
        { name = "Kibana", addresses = ["https://logs.example:5601", "https://ARB-VM.EXAMPLE.:5601"] },
        { name = "Metrics", addresses = ["logs.example:9114"] },
        { name = "Other", addresses = [] },
        { name = "Logstash", addresses = ["arb.example:5044", "logs.example:5044", "arb-alias.example.:5044", "  "] },
      ]
      instances = [
        { instance_id = "i-1", interface_id = "eni-1", private_ip = "10.0.0.10", role = "node", status = "READY", endpoints = [{ name = "Logstash", address = "logs.example:5044" }] },
        { instance_id = "i-2", interface_id = "eni-2", private_ip = "10.0.0.11", role = "node", status = "READY", endpoints = [{ name = " Logstash ", address = "logs2.example:5044" }] },
        {
          instance_id  = "i-3"
          interface_id = "eni-3"
          name         = "arb-vm.example"
          private_ip   = "10.0.0.12"
          role         = "Arbitrator"
          status       = "READY"
          endpoints = [
            { name = "Logstash", address = "arb.example:5044" },
            { name = "Metrics", address = "http://arb-alias.example:9114/metrics" },
          ]
        },
      ]
    }
  }

  assert {
    condition = (
      output.service_id == "fm-cluster-test" && output.name == "platform-logs" &&
      output.vpc_id == "vpc-test" && output.status == "READY" &&
      output.auto_created_security_group_ids == toset(["sg-service"]) &&
      output.endpoints["ElasticSearch"] == toset(["10.0.0.10:9200", "10.0.0.11:9200", "http://10.0.0.12:9200"]) &&
      output.instances["i-3"].role == "Arbitrator" &&
      contains(output.instances["i-3"].endpoints[*].address, "arb.example:5044") &&
      contains(output.endpoints["Kibana"], "https://ARB-VM.EXAMPLE.:5601") &&
      output.endpoints["Metrics"] == toset(["logs.example:9114"]) &&
      length(output.endpoints["Other"]) == 0
    )
    error_message = "Preserve service metadata, grouped addresses and the full inventory."
  }
  assert {
    condition = (
      output.elasticsearch_endpoints == tolist(["10.0.0.10:9200", "10.0.0.11:9200"]) &&
      output.kibana_endpoints == tolist(["https://logs.example:5601"]) &&
      output.logstash_endpoints == tolist(["logs.example:5044", "logs2.example:5044"]) &&
      output.logstash_beats_addresses == output.logstash_endpoints
    )
    error_message = "Client addresses must be sorted, unique and exclude the arbitrator."
  }
}

run "standalone_beats_address_without_published_logstash" {
  command = apply

  plan_options {
    replace = [aws_paas_service.this]
  }

  override_resource {
    target = aws_paas_service.this
    values = {
      endpoints = [{ name = "ElasticSearch", addresses = ["10.0.0.10:9200"] }]
      instances = [{ instance_id = "i-1", private_ip = "10.0.0.10", role = "node", endpoints = [] }]
    }
  }

  assert {
    condition     = length(output.logstash_endpoints) == 0 && output.logstash_beats_addresses == tolist(["10.0.0.10:5044"])
    error_message = "Standalone must use the private IP for Beats when K2 publishes no Logstash address."
  }
}

run "standalone_beats_address_prefers_published_logstash" {
  command = apply

  plan_options {
    replace = [aws_paas_service.this]
  }

  override_resource {
    target = aws_paas_service.this
    values = {
      endpoints = [{ name = "Logstash", addresses = ["logs.example:5044"] }]
      instances = [{ instance_id = "i-1", private_ip = "10.0.0.10", role = "node", endpoints = [] }]
    }
  }

  assert {
    condition     = output.logstash_beats_addresses == tolist(["logs.example:5044"])
    error_message = "Standalone must prefer the published Logstash address over the private IP."
  }
}

# K2 uses display names such as "elk cluster ... arbitrator". The first word
# of that label can also be the hostname of a legitimate client endpoint.
run "arbitrator_display_name_is_not_a_hostname" {
  command = apply

  variables {
    topology = "arbitrator"
  }

  plan_options {
    replace = [aws_paas_service.this]
  }

  override_resource {
    target = aws_paas_service.this
    values = {
      endpoints = [
        { name = "ElasticSearch", addresses = ["elk:9200", "10.0.0.12:9200"] },
        { name = "Kibana", addresses = ["elk:5601"] },
        { name = "Logstash", addresses = ["elk:5044", "10.0.0.11:5044"] },
      ]
      instances = [
        { instance_id = "i-a", role = "node", private_ip = "10.0.0.10", endpoints = [{ name = "Logstash", address = "elk:5044" }] },
        { instance_id = "i-b", role = "node", private_ip = "10.0.0.11", endpoints = [{ name = "Logstash", address = "10.0.0.11:5044" }] },
        { instance_id = "i-c", role = "arbitrator", name = "elk cluster example arbitrator", private_ip = "10.0.0.12", endpoints = [] },
      ]
    }
  }

  assert {
    condition = (
      output.elasticsearch_endpoints == tolist(["elk:9200"]) &&
      output.kibana_endpoints == tolist(["elk:5601"]) &&
      output.logstash_beats_addresses == tolist(["10.0.0.11:5044", "elk:5044"]) &&
      output.logstash_beats_addresses == output.logstash_endpoints
    )
    error_message = "A display name must not hide a client hostname. The arbitrator IP must still be excluded."
  }
}

run "ha_without_logstash_does_not_invent_addresses" {
  command = apply

  variables {
    topology = "cluster"
  }

  plan_options {
    replace = [aws_paas_service.this]
  }

  override_resource {
    target = aws_paas_service.this
    values = {
      endpoints = []
      instances = [
        { instance_id = "i-a", role = "node", private_ip = "10.0.0.10", endpoints = [] },
        { instance_id = "i-b", role = "node", private_ip = "10.0.0.11", endpoints = [] },
        { instance_id = "i-c", role = "node", private_ip = "10.0.0.12", endpoints = [] },
      ]
    }
  }

  assert {
    condition     = length(output.logstash_endpoints) == 0 && length(output.logstash_beats_addresses) == 0
    error_message = "Only standalone may derive a Beats address from a private IP."
  }
}

run "standalone_without_private_ip_has_no_beats_address" {
  command = apply

  plan_options {
    replace = [aws_paas_service.this]
  }

  override_resource {
    target = aws_paas_service.this
    values = {
      endpoints = []
      instances = [{ instance_id = "i-a", role = "node", private_ip = " ", endpoints = [] }]
    }
  }

  assert {
    condition     = length(output.logstash_beats_addresses) == 0
    error_message = "A blank private IP cannot be used as a Beats host."
  }
}

run "standalone_prefers_vm_logstash_endpoint" {
  command = apply

  plan_options {
    replace = [aws_paas_service.this]
  }

  override_resource {
    target = aws_paas_service.this
    values = {
      endpoints = []
      instances = [{
        instance_id = "i-a"
        role        = "node"
        private_ip  = "10.0.0.10"
        endpoints   = [{ name = "Logstash", address = "beats.example:6044" }]
      }]
    }
  }

  assert {
    condition = (
      length(output.endpoints) == 0 &&
      output.logstash_endpoints == tolist(["beats.example:6044"]) &&
      output.logstash_beats_addresses == output.logstash_endpoints
    )
    error_message = "A VM endpoint takes precedence over the standalone fallback."
  }
}
