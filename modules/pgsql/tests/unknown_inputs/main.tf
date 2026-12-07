terraform {
  required_providers {
    aws = {
      source = "c2devel/rockitcloud"
    }
  }
}

resource "terraform_data" "inputs" {
  input = {
    subnet_id          = "subnet-test"
    security_group_id  = "sg-test"
    external_user_name = "existing_user"
    password           = "mock-password"
  }
}

resource "aws_paas_pgsql_user" "external" {
  service_id = module.pgsql.service_id
  name       = terraform_data.inputs.output.external_user_name
  password   = terraform_data.inputs.output.password
}

module "pgsql" {
  source = "../.."

  name               = "unknown-inputs"
  engine_version     = "16"
  instance_type      = "c5.large"
  subnet_ids         = [terraform_data.inputs.output.subnet_id]
  security_group_ids = [terraform_data.inputs.output.security_group_id]
  root_volume        = { type = "gp2", size = 32 }
  data_volume        = { type = "gp2", size = 64 }
  users              = { app = {} }
  user_passwords     = { app = terraform_data.inputs.output.password }

  external_user_names = [aws_paas_pgsql_user.external.name]
  databases = {
    app = {
      owner = "app"
      users = [aws_paas_pgsql_user.external.name]
    }
  }
}

output "user_ids" {
  value = module.pgsql.user_ids
}

output "database_ids" {
  value = module.pgsql.database_ids
}
