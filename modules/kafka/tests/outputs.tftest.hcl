mock_provider "aws" {
  mock_data "aws_subnet" {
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
  data_volume        = { type = "gp2", size = 32 }
}

run "service_outputs_and_broker_addresses" {
  command = apply

  override_resource {
    target = aws_paas_service.this
    values = {
      id                              = "fm-kafka-test"
      status                          = "Ready"
      vpc_id                          = "vpc-test"
      auto_created_security_group_ids = ["sg-k2"]
      endpoints = [
        { name = "kafka", addresses = ["a.example:9092"] },
        { name = "kafka", addresses = ["b.example:9093"] },
      ]
      instances = [
        {
          instance_id  = "i-b"
          interface_id = "eni-b"
          private_ip   = "10.0.0.12"
          role         = "broker,coordinator"
          status       = "Ready"
          endpoints    = [{ name = "kafka-tls", address = "ssl://b.example:9093" }]
        },
        {
          instance_id  = "i-a"
          interface_id = "eni-a"
          private_ip   = "10.0.0.11"
          role         = "broker"
          status       = "Ready"
          endpoints = [
            { name = "kafka", address = "a.example:9092" },
            { name = "listener", address = "a.example:9092" },
            { name = "kafka-exporter", address = "a.example:9308" },
            { name = "metrics", address = "http://metrics.example:9092" },
            { name = "kafka", address = "https://admin.example:8443" },
            { name = "kafka", address = "SASL_SSL://[2001:db8::1]:9094" },
            { name = "kafka", address = "a.example:99999" },
            { name = "kafka", address = "a.example" },
          ]
        },
        {
          instance_id  = "i-c"
          interface_id = "eni-c"
          private_ip   = "10.0.0.13"
          role         = "coordinator"
          status       = "Ready"
          endpoints    = [{ name = "kafka", address = "c.example:9092" }]
        },
      ]
    }
  }

  assert {
    condition = (
      output.service_id == "fm-kafka-test" && output.name == "orders-kafka" &&
      output.status == "Ready" && output.vpc_id == "vpc-test" &&
      output.auto_created_security_group_ids == toset(["sg-k2"])
    )
    error_message = "Service metadata and K2-created SG IDs must be exported."
  }

  assert {
    condition = (
      output.endpoints["kafka"] == toset(["a.example:9092", "b.example:9093"]) &&
      output.instances["i-b"].role == "broker,coordinator" &&
      output.instances["i-b"].interface_id == "eni-b" &&
      output.instances["i-b"].private_ip == "10.0.0.12"
    )
    error_message = "Service endpoints must be grouped by name and instances indexed by instance ID."
  }

  assert {
    condition     = output.bootstrap_servers == tolist(["[2001:db8::1]:9094", "a.example:9092", "b.example:9093"])
    error_message = "Bootstrap addresses must preserve DNS, omit coordinator-only and exporter endpoints, and be sorted and unique."
  }
}
