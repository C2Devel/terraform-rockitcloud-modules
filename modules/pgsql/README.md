# PaaS PostgreSQL

This module manages one K2 Cloud PostgreSQL service and its configured users and databases. It uses `aws_paas_pgsql`, `aws_paas_pgsql_user`, and `aws_paas_pgsql_database` from the RockitCloud provider.

| Requirement | Version |
|---|---|
| Terraform | `>= 1.5.7` |
| `c2devel/rockitcloud` | `>= 26.2.6` |

The root configuration owns the provider configuration, credentials, region, and dependency lock file. Configure `c2devel/rockitcloud` under the local provider name `aws`, or pass the configured provider as `providers = { aws = ... }`.

## Examples

| Example | Topology | Existing network inputs |
|---|---|---|
| [Standalone](examples/standalone) | One PostgreSQL node | One subnet |
| [Two nodes with an arbitrator](examples/arbitrator) | Two database nodes and one arbitrator | Three ENIs |
| [High availability](examples/ha) | Three to six database nodes | Three subnets in distinct availability zones |

From the selected example directory, run `terraform init`, `terraform plan`, and `terraform apply`. Supply the region, instance type, security groups, SSH key name, network IDs, and the sensitive `database_password` input. Each example creates an `orders` database owned by `orders_owner` and outputs the service ID and endpoints. The HA example defaults to three nodes. Set `node_count` to 4, 5, or 6 in `terraform.tfvars` to select a larger cluster.

## Usage

```hcl
module "orders_pg" {
  source = "./modules/pgsql"

  name               = "orders-pg"
  engine_version     = "16"
  topology           = "cluster"
  replication_mode   = "synchronous"
  instance_type      = var.pg_instance_type
  subnet_ids         = var.pg_subnet_ids
  security_group_ids = var.pg_security_group_ids

  root_volume = { type = "gp2", size = 32 }
  data_volume = { type = "gp2", size = 64 }

  parameters = { max_connections = 200 }
  users = {
    orders_owner   = {}
    orders_reports = { roles = ["pg_monitor"] }
  }
  user_passwords = var.pg_passwords
  databases = {
    orders = {
      owner      = "orders_owner"
      users      = ["orders_reports"]
      locale     = "ru_RU.UTF-8"
      extensions = ["pg_trgm"]
    }
  }
}
```

Supply `var.pg_passwords` as a sensitive `map(string)` with keys `orders_owner` and `orders_reports`.

## Placement and storage

| `topology` | Nodes | Existing subnets | Existing ENIs |
|---|---|---|---|
| `single` (default) | One database node | One | One |
| `arbitrator` | Two database nodes and an arbitrator | One or three | Three |
| `cluster` | Three to six database nodes, controlled by `node_count` (default 3) | One or three | One per node |

Provide either `subnet_ids` or `network_interface_ids`, plus at least one `security_group_ids` entry. The module reads those objects to verify that they share a VPC and that three subnets use distinct availability zones. The lengths of the ID lists must be known at plan time. Individual IDs may be produced by resources during apply. A three-zone placement requires a volume type available in all selected zones. Four-node clusters are allowed and can lose quorum after losing two nodes.

The VPC requires an Internet gateway and a NAT gateway, and each service subnet needs a default route through the NAT gateway. If the root configuration creates the network in the same apply, add a dependency on the NAT route and route table associations to the module call. K2 creates its own service security group and reports its ID through `auto_created_security_group_ids`. `delete_interfaces_on_destroy` defaults to `false`.

Set `replication_mode` to `asynchronous`, `synchronous`, or `synchronous_strict` for HA. Single-node deployments omit it. `ssh_key_name` is optional. To configure instance initialization, set `user_data` and `user_data_content_type` together, using `cloud-config` or `x-shellscript`.

Both `root_volume` and `data_volume` take a type and a size in GiB. Supply `iops` for `io2` volumes. Set `auto_disk_expansion = { condition_value = 80, max_size_gb = 128 }` to enable data volume expansion where K2 supports `common:auto_disk_expansion`. The threshold is an integer from 70 to 90. The limit must be a multiple of 8 GiB within the cloud quota and exceed the current disk size, including when switching expansion off.

## Engine settings and integrations

| Input | Purpose |
|---|---|
| `engine_version` | PostgreSQL version supported by the selected K2 environment |
| `parameters` | Optional typed settings for autovacuum, connections, I/O concurrency, worker counts, memory, and WAL buffers |
| `options` | Additional PostgreSQL settings using native parameter names and string values, such as `log_min_duration_statement = "1500"` |
| `monitoring` | Existing Prometheus service ID as `monitor_by` and optional `monitoring_labels` map |
| `logging` | Existing logging service ID as `log_to` and optional `logging_tags` list |

Monitoring and logging services must share the PostgreSQL service's VPC. `shared_buffers_kib`, `effective_cache_size_kib`, `work_mem_kib`, and `maintenance_work_mem_kib` are integer KiB inputs. `wal_buffers` counts 8 KiB pages. Set typed parameters in `parameters`. Use `options` for additional settings with dot-free names.

K2 rolled back a tuning update containing `logMinDurationStatement`, including the other settings in the same request. Use `log_min_duration_statement`. After a failed update, check the effective values in `pg_settings` and run a fresh plan.

Verify integration changes at the receiver. Updated and removed metric labels appeared on fresh samples after restarting Prometheus in the tested environment. ELK applied tag changes, including an empty list, on new log records.

The provider schema lacks configuration for the 1C vendor, TLS, PgBouncer, service load balancers and their DNS names, service tags, maintenance windows, modern backup plans, and advanced user settings. [PostgreSQL provider resource](https://github.com/C2Devel/terraform-provider-rockitcloud/blob/v26.2.6/docs/resources/paas_pgsql.md)

## Users, databases, and backups

- The keys in `users` and `databases` are the names used by PostgreSQL and the Terraform instance keys. Use 1 to 31 ASCII letters, digits, or underscores, beginning with a letter. Reserved names are rejected for managed users and databases.
- Supply exactly one password per managed user in `user_passwords`. Passwords must be nonempty and exclude quotes, backticks, and backslashes. K2 returns passwords when the provider reads users, so Terraform state and saved plans can contain them, including after import.
- `users[NAME].roles` assigns service-level roles. Roles require `paas_v4_3` or later. `pg_create_subscription` requires PostgreSQL 16 or later, and `pg_maintain` requires PostgreSQL 17 or later.
- `databases[NAME].owner` is required. `databases[NAME].users` grants access to other users and can be empty. Both refer to users managed by this module or names explicitly supplied through `external_user_names`. An external `aws_paas_pgsql_user` can take `module.orders_pg.service_id` as its parent. Pass its `.name` to `external_user_names` and to the database owner or access list.
- Before deleting a user, transfer ownership of its databases and objects and revoke its access to every database. Apply those changes while the user still exists, then remove the user in a second apply. K2 returned `CannotDeleteUser` when a single apply attempted deletion before revoking database access.
- Each managed database owns its access and extension sets. Omitting either set gives an empty set. Omitted `encoding` and `locale` use K2 defaults. The provider validates the supported extensions and locales. [Database resource](https://github.com/C2Devel/terraform-provider-rockitcloud/blob/v26.2.6/docs/resources/paas_pgsql_database.md)
- The legacy schedule takes `backup_settings.enabled = true`, `bucket_name`, `user_login` and `start_time` in `HH:MM` Moscow time. It requires a backup bucket and a project user with `PaaSBackupPolicy`. Select databases with `databases[NAME].backup_enabled`.
- A full backup plan created in the K2 console produced a verified backup. To restore into a new database, set its `backup_id` and `backup_db_name` to the backup ID and source database name. When using a console plan, review changes to `backup_settings` and `backup_enabled` before applying. K2 can return saved backup details even with the legacy schedule disabled, causing a recurring difference.

Use `timeouts.service`, `timeouts.user`, and `timeouts.database` to override `create`, `update`, or `delete` durations, such as `"45m"`. The service defaults are 30m, 60m, and 15m respectively. User and database operations default to 30m each, including provider-side waiting for the service.

## Outputs

| Output | Value |
|---|---|
| `service_id`, `name`, `status`, `environment_version` | Service identity and status as reported by K2 |
| `vpc_id`, `auto_created_security_group_ids` | Service VPC and K2-managed security groups |
| `endpoints`, `instances` | Published endpoints and instance details, including roles and addresses, from K2 |
| `user_ids`, `database_ids` | Maps from names to K2 IDs for the managed objects |

## Updates and import

| Change | Provider behavior in 26.2.6 |
|---|---|
| Service name, topology, node count, version, replication mode, subnets, security groups, root volume, data volume type, SSH key, user data | Replaces the service. Plan data migration or restoration separately. |
| Existing service's ENI list | Select ENIs at creation. An in-place change can report success while the original ENIs remain attached. Refresh then plans the same change again. |
| Instance type, growth of the data volume, data volume IOPS for `io2`, auto expansion, tuning | Updated on the existing service. K2 may restart it when engine settings change. |
| Monitoring, logging, legacy backups | The provider attempts an in-place update. See the integration and backup limitations above. |
| User password or roles | Updated on the existing user. A change to its name or service ID replaces the user. |
| Database owner, access, extensions, backup selection | Updated on the existing database. |
| Database name, service ID, encoding, locale, restore source | Replaces the database. Replacement deletes its data. |

Import the service, each user, and each database at their own addresses.

```sh
terraform import 'module.orders_pg.aws_paas_pgsql.this' 'fm-cluster-EXAMPLE'
terraform import 'module.orders_pg.aws_paas_pgsql_user.this["orders_owner"]' 'fm-cluster-EXAMPLE/USER-ID'
terraform import 'module.orders_pg.aws_paas_pgsql_database.this["orders"]' 'fm-cluster-EXAMPLE/DATABASE-ID'
```

For migration from `aws_paas_service`, Terraform 1.7 or later supports a `removed` block with `destroy = false` for the old resource and an `import` block for the same cloud ID at the new address. Import any formerly inline users and databases individually. Match the existing settings in configuration and review the migration plan for service or database replacements before applying. [Provider migration and import instructions](https://github.com/C2Devel/terraform-provider-rockitcloud/blob/v26.2.6/docs/resources/paas_pgsql.md#import)

## Tests

Run `terraform init` and `terraform test` from this directory with Terraform 1.7 or later. The test suite uses a mock provider and requires no cloud credentials.
