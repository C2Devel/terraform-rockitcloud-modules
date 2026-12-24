resource "aws_paas_pgsql_database" "this" {
  for_each = var.databases

  service_id     = aws_paas_pgsql.this.id
  name           = each.key
  owner          = lookup(local.managed_user_names, each.value.owner, each.value.owner)
  users          = [for name in each.value.users : lookup(local.managed_user_names, name, name)]
  extensions     = each.value.extensions
  locale         = each.value.locale
  encoding       = each.value.encoding
  backup_enabled = each.value.backup_enabled
  backup_id      = each.value.backup_id
  backup_db_name = each.value.backup_db_name

  timeouts {
    create = var.timeouts.database.create
    update = var.timeouts.database.update
    delete = var.timeouts.database.delete
  }

  lifecycle {
    precondition {
      condition = (
        each.value.owner != null &&
        length(setsubtract(setunion([each.value.owner], each.value.users), local.allowed_user_names)) == 0
      )
      error_message = "The database owner and all users with access must be declared in users or external_user_names."
    }

    precondition {
      condition = (
        (each.value.owner == null ? true : !contains(each.value.users, each.value.owner)) &&
        length(each.value.users) <= 1000
      )
      error_message = "A database may grant access to at most 1000 users and must omit its owner from that list."
    }

    precondition {
      condition = (
        (each.value.backup_id == null && each.value.backup_db_name == null) ||
        (try(trimspace(each.value.backup_id) != "", false) && try(trimspace(each.value.backup_db_name) != "", false))
      )
      error_message = "Set backup_id and backup_db_name together to restore a database."
    }

    precondition {
      condition     = !each.value.backup_enabled || try(var.backup_settings.enabled, false)
      error_message = "A database with backup_enabled requires backup_settings.enabled on the service."
    }
  }
}
