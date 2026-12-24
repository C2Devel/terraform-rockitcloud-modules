# K2 Cloud PaaS MySQL

Creates one managed MySQL-family service through the Rockit Cloud Terraform provider.
The calling configuration supplies the region, existing network, security groups,
SSH key, instance type and disks. Subnets need outbound Internet access through NAT.
When the caller creates routes, pass a dependency on their readiness to the module.

See the [standalone](examples/standalone), [three-node HA](examples/ha), and
[two nodes with an arbitrator](examples/arbitrator) examples. Supply either
subnet IDs or existing network interface IDs. Service nodes, network interfaces,
and access rules are subject to the selected K2 environment and topology.

K2 can attach its own security groups to the service interfaces alongside
the groups supplied in `security_group_ids`. Use the
`auto_created_security_group_ids` output to identify those groups and the
`instances` output to find the affected interfaces. When restricting
client access to TCP/3306, inspect the inbound rules of every group
attached to each interface. A narrow rule in a supplied group does not
remove access granted by another attached group.

Select the engine with `vendor` and `engine_version`. The examples use
`vendor = "mysql"` and `engine_version = "8.4"`. Optional inputs include
`mysql_parameters`, `options`, `galera_options`, disk auto expansion, backups,
monitoring and logging. Link database grants to keys in `users` and pass
passwords in the separate sensitive `user_passwords` map. Terraform state
contains these passwords. The module exports service details and connection
endpoints.

The module orders users, databases, and database grants by their SQL
names. To rename a user key, update its references in `user_passwords`
and the database grants. Keeping SQL names and settings the same preserves
the provider blocks. An existing service whose state uses a different
block order can show a one-time in-place update when upgrading to this
ordering. Review the first plan after upgrading.

The provider schema in 26.2.4 does not expose TLS, managed PaaS load balancers
or service tags. The module rejects requests for these features. Its backup
block configures the provider's basic backup schedule. Omitted engine
parameters can still receive provider defaults, which can differ from the
web console's Auto mode.

## Tested configurations and changes to existing services

In K2 `ru-msk` with RockitCloud 26.2.4, MySQL 8.4, MariaDB 10.11,
11.4 and 11.8, and Percona 8.4 were deployed in all five subnet layouts:
one subnet for standalone, and one or three subnets for HA and arbitrator.
The four Percona HA and arbitrator runs used an explicit `pxc_strict_mode`.
Version availability and accepted engine options depend on the PaaS environment.

| Input | Effect when changing an existing service on 26.2.4 |
| --- | --- |
| `name`, `topology`, `vendor`, `engine_version` | Plan for service replacement. A replacement creates a fresh database service. Prepare and verify a restore before replacing a service with data. |
| `vpc_id`, `subnet_ids`, `security_group_ids`, `network_interface_ids` | The module checks VPC membership. Changing subnets or the set of security groups can replace the service. Reordering subnets or security groups produced a clean live plan. Reordering ENIs preserved the set on mock. An in-place switch of ENI membership has not been verified. |
| `root_volume`, `data_volume.type`, `ssh_key_name`, `user_data`, `user_data_content_type` | Replacement-sensitive fields. Supply user data and its content type together. |
| `instance_type`, `data_volume.size`, `data_volume.iops`, `auto_disk_expansion` | The tested instance change, disk growth, io2 IOPS change and automatic expansion preserved the service ID. A shrink plan was observed but never applied. |
| `mysql_parameters`, `options`, `galera_options` | Most engine settings and the options maps can replace the service. Binary logging and retention were changed in place. Use retention of 1–365 days with logging enabled and remove retention when disabling it. |
| `users`, `user_passwords`, `databases` | Account creation, credential rotation and grant changes work in place. K2 requires unique account names across hosts. Omit host for the default `%`. K2 rejected changing an existing account's host or a database's charset/collation. Changing the SQL database name created an empty database and removed the original data. |
| `backup_settings`, database backup fields | Scheduled dumps and SQL restore from S3 were verified. See Backups for disabled schedules and restore by catalog ID. |
| `monitoring`, `logging` | Receiver changes are service updates. Check arrival of metrics and logs at the receiver. A Prometheus label change on the test stand became visible after a receiver restart. |
| `delete_interfaces_on_destroy`, `timeouts` | The deletion policy applies to **caller-supplied ENIs as well**. With the default `false`, ENIs survived deletion and could be reused. With `true`, K2 deleted them. Timeouts control how long Terraform waits. After a timeout, inspect the operation in K2 before retrying. |
| `tls`, `load_balancers`, `display_name`, `tags` | Reserved inputs. The module rejects configuration of these features on this provider contract. |

During same-name replacement K2 occasionally returned `InvalidServiceName`
after deleting the old service. Check the service by ID and name before
retrying. A later apply succeeded in the recorded runs.

## Import

Import an existing service into `module.mysql.aws_paas_service.this` using
its PaaS service ID. Inspect the first plan before applying it.

RockitCloud 26.2.4 can propose replacement after a standalone MySQL
import because `DescribeService` omits `arbitrator_required` and the
provider treats its schema default of `false` as a change requiring
replacement. If the first plan after import shows this replacement,
pause before applying. If the service was already managed by Terraform,
restore its pre-import state snapshot. For a service without a prior
state, clean adoption requires a provider fix. Review other import
differences separately, including backup settings and default engine
parameters.

With Percona 8.4 in HA or arbitrator topology, RockitCloud 26.2.4 can
propose replacing an existing service when `mysql.pxc_strict_mode` changes
from a value returned by K2 to `null`. If your plan shows this diff,
set `mysql_parameters.pxc_strict_mode` to the service's current value
shown on the left side of the diff, then run the plan again. Both
`DISABLED` and `PERMISSIVE` were observed in testing. This field is
replacement-sensitive, so verify the current value before choosing it.

## Backups

To disable a configured schedule, set `backup_settings.enabled = false`
and set `backup_enabled = false` on databases you want to exclude. K2 can
continue returning the previous schedule settings after it is disabled.
If a later plan proposes clearing those settings, keep the values K2
returns in the disabled block and check the plan again. With
`backup_settings = null`, RockitCloud 26.2.4 omits the backup settings
from the update request.

For database restore, `databases[*].backup_id` takes an ID from the PaaS
backup catalog. An S3 object key can be used to download a SQL dump and
restore it with a MySQL client. Scheduled dump creation, retention expiry and
SQL restore were observed. Restore through `backup_id` still requires a live
check with a catalog ID. The module exposes the basic schedule only. Advanced
backup plans and point-in-time recovery are outside this contract.

## Module structure and input handling

`main.tf` declares the service and its cross-input preconditions. `network.tf`
reads the supplied subnets, interfaces and security groups. `locals.tf` adapts
nullable engine parameters to the provider's string representation and defines
shared validation metadata. `variables.tf` defines the public types;
`outputs.tf` exports selected service attributes without user passwords.
The service address remains `aws_paas_service.this`; network data sources retain
their index-based addresses. No state migration is needed for this refactor.

Inputs with non-null defaults use those defaults even when explicitly passed
`null`: network lists, options, users, passwords, databases, tags,
`mysql_parameters`, `topology`, and `delete_interfaces_on_destroy`.
Optional configuration blocks still use `null` to mean omitted. Individual
engine parameters preserve `null`, `false`, and `0` in the adapter; the provider
can subsequently apply its own defaults.

Both `options` and `galera_options` reserve the snake_case and camelCase
names of typed engine parameters, plus `vendor`, `version`, `tls`,
`tls_enforce`, and `tlsEnforce`. Use the typed inputs for engine settings.
Reserved names are rejected even when the corresponding typed input is omitted.

For additional engine options, use the name accepted by your K2 engine
environment. In the tested Percona 8.4 environment, K2 passed
`options.maxExecutionTime` to `mysqld`, which rejected it and failed to
start. `options = { max_execution_time = "60000" }` worked and was
verified with SQL. The separate `galera_options = { debug = "yes" }`
test also worked.

Network list lengths and user/database map keys must be known during plan;
the IDs and password values may be unknown until apply. All selected network
objects must belong to `vpc_id`. Standalone accepts one subnet or one interface;
HA accepts one or three subnets, or three interfaces. Three subnets must be in
distinct availability zones. Deployment with one existing ENI in standalone and
three distinct existing ENIs in both HA modes was verified on MySQL 8.4.

## Development checks

The module requires Terraform >= 1.5.7 and RockitCloud >= 26.2.4.
The live verification in this guide used RockitCloud 26.2.4. Check the
plan against your configuration before adopting a newer provider version.
Mock tests require Terraform >= 1.7. Run `terraform init`,
`terraform fmt -check -recursive`, `terraform validate`, and `terraform test`
from this directory. When an installation mirror does not supply 26.x, use a
separate CLI configuration with `provider_installation { direct {} }` via
`TF_CLI_CONFIG_FILE`. Do not change the user's global CLI configuration.

Tests use a mock provider. The reordering scenarios create their baseline
with a mock `apply`; the other scenarios use `plan`. No cloud credentials
or paid resources are needed. The unknown-input fixture uses `terraform_data`
to model values produced during apply. Tests cover topology, network ownership,
nullable parameters, optional blocks, user references, and rejected combinations.
They do not establish API compatibility or a clean plan against a live service.
