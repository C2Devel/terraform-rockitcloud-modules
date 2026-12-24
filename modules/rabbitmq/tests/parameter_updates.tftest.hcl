mock_provider "aws" {
  mock_data "aws_subnet" {
    defaults = { vpc_id = "vpc-test", availability_zone = "zone-a" }
  }
  mock_data "aws_security_group" {
    defaults = { vpc_id = "vpc-test" }
  }
}

variables {
  name               = "orders-rmq"
  engine_version     = "4.2"
  instance_type      = "c5.2large"
  subnet_ids         = ["subnet-a"]
  security_group_ids = ["sg-test"]
  password           = "MockBrokerPassword123"
  data_volume        = { type = "gp2", size = 64 }

  monitoring          = "enabled"
  monitoring_settings = { monitor_by = "fm-cluster-prom", monitoring_labels = { qa_run = "orders" } }
  logging             = "enabled"
  logging_settings    = { log_to = "fm-cluster-logs", logging_tags = ["orders"] }
}

run "create_broker_with_integrations" {
  command = apply

  assert {
    condition = (
      length(aws_paas_service.this.rabbitmq[0].options) == 0 &&
      one(aws_paas_service.this.rabbitmq[0].monitoring).monitoring_labels == var.monitoring_settings.monitoring_labels &&
      one(aws_paas_service.this.rabbitmq[0].logging).logging_tags == var.logging_settings.logging_tags
    )
    error_message = "Start with both integrations configured and no custom broker options."
  }
}

run "set_native_options" {
  command = apply

  variables {
    options = {
      heartbeat               = "75"
      consumer_timeout        = "1200000"
      "management.rates_mode" = "none"
    }
  }

  assert {
    condition = (
      output.service_id == run.create_broker_with_integrations.service_id &&
      aws_paas_service.this.rabbitmq[0].options == var.options
    )
    error_message = "The existing broker must receive all three native keys and their string values."
  }
}

run "change_dotted_key_and_clear_labels_and_tags" {
  command = apply

  variables {
    options = {
      heartbeat               = "75"
      consumer_timeout        = "1200000"
      "management.rates_mode" = "detailed"
    }
    monitoring_settings = { monitor_by = "fm-cluster-prom", monitoring_labels = {} }
    logging_settings    = { log_to = "fm-cluster-logs", logging_tags = [] }
  }

  assert {
    condition = (
      output.service_id == run.create_broker_with_integrations.service_id &&
      aws_paas_service.this.rabbitmq[0].options == var.options &&
      one(aws_paas_service.this.rabbitmq[0].monitoring).monitor_by == var.monitoring_settings.monitor_by &&
      one(aws_paas_service.this.rabbitmq[0].logging).log_to == var.logging_settings.log_to &&
      length(one(aws_paas_service.this.rabbitmq[0].monitoring).monitoring_labels) == 0 &&
      length(one(aws_paas_service.this.rabbitmq[0].logging).logging_tags) == 0
    )
    error_message = "Clearing labels and tags must keep both integrations active while updating the dotted option."
  }
}

run "remove_only_dotted_key_and_restore_integrations" {
  command = apply

  variables {
    options = { heartbeat = "75", consumer_timeout = "1200000" }
  }

  assert {
    condition = (
      output.service_id == run.create_broker_with_integrations.service_id &&
      aws_paas_service.this.rabbitmq[0].options == var.options &&
      one(aws_paas_service.this.rabbitmq[0].monitoring).monitoring_labels == var.monitoring_settings.monitoring_labels &&
      one(aws_paas_service.this.rabbitmq[0].logging).logging_tags == var.logging_settings.logging_tags
    )
    error_message = "Removing management.rates_mode must preserve the other options and restore the configured labels and tags."
  }
}
