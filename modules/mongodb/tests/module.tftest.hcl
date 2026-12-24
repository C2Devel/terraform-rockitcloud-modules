mock_provider "aws" {
  mock_data "aws_subnet" {
    defaults = {
      vpc_id            = "vpc-test"
      availability_zone = "zone-a"
    }
  }

  mock_data "aws_network_interface" {
    defaults = { vpc_id = "vpc-test" }
  }

  mock_data "aws_security_group" {
    defaults = { vpc_id = "vpc-test" }
  }
}

variables {
  name               = "test-mongodb"
  engine_version     = "7.0"
  instance_type      = "c5.large"
  subnet_ids         = ["subnet-a"]
  security_group_ids = ["sg-test"]
  data_volume        = { type = "gp2", size = 64 }
}

run "standalone_defaults" {
  command = plan

  assert {
    condition = (
      !aws_paas_service.this.high_availability &&
      !aws_paas_service.this.arbitrator_required &&
      !aws_paas_service.this.delete_interfaces_on_destroy &&
      aws_paas_service.this.mongodb[0].class == "database" &&
      aws_paas_service.this.mongodb[0].version == "7.0" &&
      aws_paas_service.this.root_volume[0].type == "gp2" &&
      aws_paas_service.this.root_volume[0].size == 32 &&
      aws_paas_service.this.mongodb[0].slowms == null &&
      length(aws_paas_service.this.backup_settings) == 0
    )
    error_message = "Standalone must use the default root volume, leave profiling threshold and backup schedule unset, and preserve interfaces on destroy."
  }
}

run "arbitrator_three_zones" {
  command = plan

  variables {
    topology   = "arbitrator"
    subnet_ids = ["subnet-a", "subnet-b", "subnet-c"]
  }

  override_data {
    target = data.aws_subnet.selected[1]
    values = { vpc_id = "vpc-test", availability_zone = "zone-b" }
  }

  override_data {
    target = data.aws_subnet.selected[2]
    values = { vpc_id = "vpc-test", availability_zone = "zone-c" }
  }

  assert {
    condition     = aws_paas_service.this.high_availability && aws_paas_service.this.arbitrator_required && local.instance_qty == null
    error_message = "Arbitrator topology must let K2 choose the two data nodes and the arbitrator."
  }
}

run "replica_set_defaults_to_three" {
  command = plan

  variables {
    topology = "replica_set"
  }

  assert {
    condition = (
      aws_paas_service.this.high_availability &&
      !aws_paas_service.this.arbitrator_required &&
      aws_paas_service.this.instance_qty == 3
    )
    error_message = "A subnet-based replica_set defaults to three data nodes without an arbitrator."
  }
}

run "replica_set_accepts_four" {
  command = plan

  variables {
    topology   = "replica_set"
    node_count = 4
  }

  assert {
    condition     = aws_paas_service.this.instance_qty == 4
    error_message = "The provider must receive four nodes when explicitly requested."
  }
}

run "replica_set_accepts_five" {
  command = plan

  variables {
    topology   = "replica_set"
    node_count = 5
  }

  assert {
    condition     = aws_paas_service.this.instance_qty == 5
    error_message = "The provider must receive five nodes when explicitly requested."
  }
}

run "replica_set_infers_six_from_interfaces" {
  command = plan

  variables {
    topology              = "replica_set"
    subnet_ids            = []
    network_interface_ids = ["eni-a", "eni-b", "eni-c", "eni-d", "eni-e", "eni-f"]
  }

  assert {
    condition     = aws_paas_service.this.instance_qty == 6 && aws_paas_service.this.network_interface_ids == toset(var.network_interface_ids)
    error_message = "The number of supplied interfaces must determine the node count."
  }
}

run "engine_parameters_and_integrations" {
  command = plan

  variables {
    engine_version = "8.0"
    ssh_key_name   = "fixture-key"
    parameters = {
      maxconns                      = 10
      profile                       = "all"
      slowms                        = 0
      quiet                         = false
      verbositylevel                = "vvvvv"
      journal_commit_interval       = 500
      storage_engine_cache_size_gib = 1.5
    }
    options             = { extraSetting = "example" }
    data_volume         = { type = "io2", size = 64, iops = 1000 }
    auto_disk_expansion = { condition_value = 70, max_size_gb = 72 }
    monitoring          = { monitor_by = "fm-cluster-prometheus", monitoring_labels = { env_2 = "staging / EU-1", empty = "" } }
    logging             = { log_to = "fm-cluster-logs", logging_tags = ["mongo", "test"] }
  }

  assert {
    condition = (
      aws_paas_service.this.ssh_key_name == "fixture-key" &&
      aws_paas_service.this.mongodb[0].version == "8.0" &&
      aws_paas_service.this.mongodb[0].maxconns == 10 &&
      aws_paas_service.this.mongodb[0].profile == "all" &&
      aws_paas_service.this.mongodb[0].slowms == 0 &&
      aws_paas_service.this.mongodb[0].quiet == false &&
      aws_paas_service.this.mongodb[0].verbositylevel == "vvvvv" &&
      aws_paas_service.this.mongodb[0].journal_commit_interval == 500 &&
      aws_paas_service.this.mongodb[0].storage_engine_cache_size == 1.5 &&
      aws_paas_service.this.mongodb[0].options["extraSetting"] == "example"
    )
    error_message = "The provider must receive all configured MongoDB fields, including explicit zero, false and a fractional cache size."
  }

  assert {
    condition = (
      aws_paas_service.this.mongodb[0].monitoring[0].monitor_by == "fm-cluster-prometheus" &&
      aws_paas_service.this.mongodb[0].monitoring[0].monitoring_labels == tomap({ env_2 = "staging / EU-1", empty = "" }) &&
      aws_paas_service.this.mongodb[0].logging[0].log_to == "fm-cluster-logs" &&
      aws_paas_service.this.mongodb[0].logging[0].logging_tags == toset(["mongo", "test"]) &&
      aws_paas_service.this.data_volume[0].iops == 1000 &&
      aws_paas_service.this.auto_disk_expansion[0].enabled &&
      aws_paas_service.this.auto_disk_expansion[0].condition_value == 70 &&
      aws_paas_service.this.auto_disk_expansion[0].max_size_gb == 72
    )
    error_message = "The provider must receive the selected integrations, io2 IOPS and expansion settings."
  }
}

run "backup_users_databases_and_grants" {
  command = plan

  variables {
    users          = ["writer", "reader"]
    user_passwords = { writer = "test-writer-password", reader = "test-reader-password" }
    databases = {
      events = { grants = { writer = ["readWrite"] } }
      app    = { backup_enabled = true, grants = { writer = ["readWrite", "dbAdmin"], reader = ["read"] } }
    }
    backup_settings = {
      enabled            = true
      bucket_name        = "example-mongo-backups"
      user_login         = "backup@example.test"
      start_time         = "02:30"
      expiration_days    = 3650
      notification_email = "alerts@example.test"
    }
  }

  assert {
    condition = (
      aws_paas_service.this.mongodb[0].user[0].name == "reader" &&
      aws_paas_service.this.mongodb[0].user[1].name == "writer" &&
      aws_paas_service.this.mongodb[0].user[1].password == var.user_passwords["writer"] &&
      aws_paas_service.this.mongodb[0].database[0].name == "app" &&
      aws_paas_service.this.mongodb[0].database[1].name == "events" &&
      aws_paas_service.this.mongodb[0].database[0].backup_enabled &&
      !aws_paas_service.this.mongodb[0].database[1].backup_enabled &&
      aws_paas_service.this.mongodb[0].database[0].user[0].name == "reader" &&
      aws_paas_service.this.mongodb[0].database[0].user[0].roles == toset(["read"]) &&
      aws_paas_service.this.mongodb[0].database[0].user[1].roles == toset(["dbAdmin", "readWrite"])
    )
    error_message = "The service must receive names, passwords, backup flags and roles with deterministic block ordering."
  }

  assert {
    condition = (
      aws_paas_service.this.backup_settings[0].enabled &&
      aws_paas_service.this.backup_settings[0].bucket_name == "example-mongo-backups" &&
      aws_paas_service.this.backup_settings[0].user_login == "backup@example.test" &&
      aws_paas_service.this.backup_settings[0].start_time == "02:30" &&
      aws_paas_service.this.backup_settings[0].expiration_days == 3650 &&
      aws_paas_service.this.backup_settings[0].notification_email == "alerts@example.test"
    )
    error_message = "All supplied backup settings must reach the provider."
  }
}

run "disable_backup_and_expansion_explicitly" {
  command = plan

  variables {
    backup_settings     = { enabled = false }
    auto_disk_expansion = { enabled = false, condition_value = 90, max_size_gb = 128 }
  }

  assert {
    condition     = !aws_paas_service.this.backup_settings[0].enabled && !aws_paas_service.this.auto_disk_expansion[0].enabled
    error_message = "An explicitly disabled schedule or expansion must produce a block with enabled = false."
  }
}

run "maximum_engine_boundaries" {
  command = plan

  variables {
    parameters = {
      maxconns                      = 51200
      slowms                        = 36000000
      quiet                         = true
      journal_commit_interval       = 1
      storage_engine_cache_size_gib = 100000
    }
  }

  assert {
    condition = (
      aws_paas_service.this.mongodb[0].maxconns == 51200 &&
      aws_paas_service.this.mongodb[0].slowms == 36000000 &&
      aws_paas_service.this.mongodb[0].quiet &&
      aws_paas_service.this.mongodb[0].journal_commit_interval == 1 &&
      aws_paas_service.this.mongodb[0].storage_engine_cache_size == 100000
    )
    error_message = "Valid boundary values must reach the provider."
  }
}

run "arbitrator_interfaces_and_outputs" {
  command = apply

  variables {
    topology              = "arbitrator"
    subnet_ids            = []
    network_interface_ids = ["eni-a", "eni-b", "eni-c"]
  }

  override_resource {
    target = aws_paas_service.this
    values = {
      id                              = "fm-cluster-test"
      status                          = "READY"
      vpc_id                          = "vpc-test"
      auto_created_security_group_ids = ["sg-service"]
      endpoints                       = [{ name = "mongodb", addresses = ["db-a.example.test", "db-b.example.test"] }]
      instances = [
        { interface_id = "eni-c", role = "arbitrator" },
        { interface_id = "eni-a", role = "primary" },
        { interface_id = "eni-b", role = "secondary" },
      ]
    }
  }

  assert {
    condition = (
      output.service_id == "fm-cluster-test" &&
      output.name == "test-mongodb" &&
      output.status == "READY" &&
      output.vpc_id == "vpc-test" &&
      output.auto_created_security_group_ids == toset(["sg-service"]) &&
      output.endpoints == aws_paas_service.this.endpoints &&
      output.instances == aws_paas_service.this.instances &&
      toset(output.instances[*].interface_id) == toset(var.network_interface_ids)
    )
    error_message = "The outputs must preserve the identity, named endpoints and instance details returned by K2."
  }
}

run "changed_eni_with_unchanged_attachments" {
  command = plan

  variables {
    topology              = "arbitrator"
    subnet_ids            = []
    network_interface_ids = ["eni-a", "eni-b", "eni-other"]
  }

  expect_failures = [aws_paas_service.this]
}

run "network_ids_known_after_apply" {
  command = apply

  module {
    source = "./tests/unknown_network"
  }

  override_resource {
    target = module.mongodb.aws_paas_service.this
    values = {
      vpc_id    = "vpc-test"
      instances = [{ interface_id = "eni-a" }, { interface_id = "eni-b" }, { interface_id = "eni-c" }]
    }
  }

  assert {
    condition     = output.vpc_id == "vpc-test"
    error_message = "The service must resolve its network lookups after the caller's IDs become known."
  }
}
