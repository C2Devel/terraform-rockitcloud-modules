mock_provider "aws" {
  mock_data "aws_network_interface" {
    defaults = {
      vpc_id            = "vpc-test"
      availability_zone = "zone-a"
    }
  }

  mock_data "aws_security_group" {
    defaults = { vpc_id = "vpc-test" }
  }

  mock_resource "aws_paas_service" {
    defaults = {
      nodes = [{ main = [{ role = "node" }], coordinator = [{ role = "coordinator" }] }]
      # Include a client-like endpoint on coordinators to exercise role filtering.
      instances = [
        for id in [8, 7, 6, 5, 4, 3, 2, 1] : {
          instance_id  = "i-${id}"
          interface_id = "eni-${id}"
          role         = id <= 5 ? "node" : "coordinator"
          endpoints    = [{ name = "Apache Kafka", address = "10.0.0.${id}:9092" }]
        }
      ]
    }
  }
}

variables {
  name                  = "dedicated-kafka"
  engine_version        = "3.7.0"
  instance_type         = "c5.2large"
  topology              = "dedicated"
  network_interface_ids = [for id in range(1, 9) : "eni-${id}"]
  security_group_ids    = ["sg-test"]
  data_volume           = { type = "gp2", size = 32 }
  coordinator           = { instance_type = "c5.2large", data_volume = { type = "io2", size = 16, iops = 800 } }
}

run "dedicated_brokers_on_existing_interfaces" {
  command = apply

  assert {
    condition = (
      length(output.instances) == 8 &&
      !aws_paas_service.this.delete_interfaces_on_destroy &&
      output.bootstrap_servers == tolist([for id in range(1, 6) : "10.0.0.${id}:9092"])
    )
    error_message = "Keep all eight supplied ENIs and return only the five broker endpoints."
  }
}

run "reject_replacing_one_attached_interface" {
  command = plan

  variables {
    network_interface_ids = [for id in range(2, 10) : "eni-${id}"]
  }

  expect_failures = [aws_paas_service.this]
}
