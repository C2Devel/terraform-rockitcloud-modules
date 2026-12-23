resource "aws_paas_pgsql_user" "this" {
  for_each = var.users

  service_id = aws_paas_pgsql.this.id
  name       = each.key
  password   = lookup(var.user_passwords, each.key, null)
  roles      = each.value.roles

  timeouts {
    create = var.timeouts.user.create
    update = var.timeouts.user.update
    delete = var.timeouts.user.delete
  }

  lifecycle {
    precondition {
      condition     = contains(local.password_names, each.key)
      error_message = "Supply a password in user_passwords for each managed user."
    }

    precondition {
      condition     = !contains(var.external_user_names, each.key)
      error_message = "A managed user must not also appear in external_user_names."
    }

    precondition {
      condition = (
        (!contains(each.value.roles, "pg_create_subscription") || local.engine_major >= 16) &&
        (!contains(each.value.roles, "pg_maintain") || local.engine_major >= 17)
      )
      error_message = "pg_create_subscription requires PostgreSQL 16 or later, and pg_maintain requires PostgreSQL 17 or later."
    }
  }
}
