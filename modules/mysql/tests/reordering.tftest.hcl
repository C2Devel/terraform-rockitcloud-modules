mock_provider "aws" {
  mock_data "aws_network_interface" {
    defaults = { vpc_id = "vpc-test" }
  }

  mock_data "aws_security_group" {
    defaults = { vpc_id = "vpc-test" }
  }
}

variables {
  name                  = "test-mysql"
  topology              = "ha"
  vendor                = "mysql"
  engine_version        = "8.4"
  vpc_id                = "vpc-test"
  network_interface_ids = ["eni-a", "eni-b", "eni-c"]
  security_group_ids    = ["sg-test"]
  instance_type         = "c5.large"
  ssh_key_name          = "test-key"
  root_volume           = { type = "gp2", size = 32 }
  data_volume           = { type = "gp2", size = 64 }

  users = {
    a_app    = { name = "app" }
    z_reader = { name = "reader", host = "192.0.2.10" }
  }
  user_passwords = {
    a_app    = "mock-app-password"
    z_reader = "mock-reader-password"
  }
  databases = {
    a_main = {
      name = "main"
      users = {
        a_app    = { privileges = ["SELECT", "INSERT"] }
        z_reader = { privileges = ["SELECT"] }
      }
    }
    z_logs = { name = "logs", users = { z_reader = { privileges = ["SELECT"] } } }
  }
}

run "create_baseline" {
  command = apply
}

run "reorder_network_interfaces" {
  command = plan

  variables {
    network_interface_ids = ["eni-c", "eni-a", "eni-b"]
  }

  assert {
    condition     = aws_paas_service.this.network_interface_ids == toset(["eni-a", "eni-b", "eni-c"])
    error_message = "Reordering the input must preserve the set of service interfaces."
  }
}

run "rename_user_and_database_keys" {
  command = plan

  variables {
    users = {
      z_app    = { name = "app" }
      a_reader = { name = "reader", host = "192.0.2.10" }
    }
    user_passwords = {
      z_app    = "mock-app-password"
      a_reader = "mock-reader-password"
    }
    databases = {
      z_main = {
        name = "main"
        users = {
          z_app    = { privileges = ["SELECT", "INSERT"] }
          a_reader = { privileges = ["SELECT"] }
        }
      }
      a_logs = { name = "logs", users = { a_reader = { privileges = ["SELECT"] } } }
    }
  }

  assert {
    condition = tomap({
      for user in aws_paas_service.this.mysql[0].user : user.name => user.password
    }) == tomap({ app = "mock-app-password", reader = "mock-reader-password" })
    error_message = "Renaming the input keys must keep each password associated with its account."
  }

  assert {
    condition = (
      aws_paas_service.this.mysql[0].user[*].name == tolist(["app", "reader"]) &&
      aws_paas_service.this.mysql[0].database[*].name == tolist(["logs", "main"]) &&
      aws_paas_service.this.mysql[0].database[0].user[0].name == "reader" &&
      aws_paas_service.this.mysql[0].database[0].user[0].privileges == toset(["SELECT"]) &&
      aws_paas_service.this.mysql[0].database[1].user[*].name == tolist(["app", "reader"]) &&
      aws_paas_service.this.mysql[0].database[1].user[0].privileges == toset(["SELECT", "INSERT"]) &&
      aws_paas_service.this.mysql[0].database[1].user[1].privileges == toset(["SELECT"])
    )
    error_message = "Accounts, databases, and grants must stay sorted by SQL name and preserve their privileges after a key rename."
  }
}
