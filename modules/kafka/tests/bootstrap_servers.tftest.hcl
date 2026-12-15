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

run "bootstrap_servers_for_k2_node_role" {
  command = apply

  variables {
    broker_count = 3
  }

  override_resource {
    target = aws_paas_service.this
    values = {
      nodes = [
        { main = [{ role = "node,coordinator" }], coordinator = [] },
      ]
      instances = [
        {
          instance_id = "i-broker"
          role        = "node,coordinator"
          endpoints   = [{ name = "Apache Kafka", address = "172.31.0.9:9092" }]
        },
        {
          instance_id = "i-broker-2"
          role        = "Coordinator, NODE"
          endpoints   = [{ name = "Apache Kafka", address = "172.31.0.10:9092" }]
        },
        {
          instance_id = "i-broker-3"
          role        = "node, coordinator"
          endpoints   = [{ name = "Apache Kafka", address = "172.31.0.11:9092" }]
        },
      ]
    }
  }

  assert {
    condition     = output.bootstrap_servers == tolist(["172.31.0.10:9092", "172.31.0.11:9092", "172.31.0.9:9092"])
    error_message = "All combined brokers must be included regardless of role order, case or spacing."
  }
}
