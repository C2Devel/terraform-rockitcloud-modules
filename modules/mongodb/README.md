# RockitCloud MongoDB

Each module call manages one MongoDB PaaS service through `aws_paas_service.this`. K2 provisions the instances and its service security group. The caller supplies an existing network and its access rules.

## Requirements

- Terraform 1.5.7 or later. The mock tests require Terraform 1.7 or later.
- `c2devel/rockitcloud` 26.2.6 or later. The baseline is 26.2.6.
- Configure the `aws` provider in the calling module with the K2 region. Supply credentials through a shared profile or `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY`.

## Usage

```hcl
module "mongodb" {
  source = "../terraform-rockitcloud-modules/modules/mongodb"

  name               = "orders-mongo"
  engine_version     = "7.0"
  instance_type      = var.instance_type
  subnet_ids         = var.subnet_ids
  security_group_ids = var.security_group_ids
  data_volume        = { type = "gp2", size = 64 }
}
```

## Examples

| Example | Topology | Network inputs |
| --- | --- | --- |
| [Standalone](examples/standalone) | One data node | One existing subnet ID |
| [Arbitrator](examples/arbitrator) | Two data nodes and one voting arbitrator | Three free ENIs in the same VPC |
| [Replica set](examples/replica_set) | Three to six data nodes. Set `node_count`, which defaults to 3. | One existing subnet or three in distinct zones |

Each example creates the `orders` database and an `orders_app` user with `readWrite`. Supply the password through `TF_VAR_orders_app_password` and set the region, instance type, network IDs, and security groups for your project. The replica set example also needs a backup bucket and a backup user login. Run `terraform init` and `terraform plan` from the chosen example directory.

## Topology and network

| `topology` | Instances | `node_count` | Existing ENIs |
| --- | --- | --- | --- |
| `standalone` | One data node | Omit | One |
| `arbitrator` | Two data nodes and one voting arbitrator | Omit | Three |
| `replica_set` | Three to six data nodes | Default is three with subnets or the number of ENIs. An explicit count must match the ENI count when supplied. | One per node |

Choose either `subnet_ids` or `network_interface_ids`. Standalone uses one subnet. High availability uses one subnet or three subnets in distinct availability zones. For manual ENI placement, use free interfaces at creation and distribute them as evenly as possible across the selected zones. The lists must have known lengths at plan time. Individual IDs can come from resources created during apply. The selected subnets or ENIs and all `security_group_ids` must belong to the same VPC.

K2 requires an internet gateway, NAT, and a default route for outbound internet access. Provide at least one security group and grant clients access to TCP/27017. K2 adds a group for communication between nodes. Set `ssh_key_name` to use an existing key pair. `delete_interfaces_on_destroy` defaults to `false`, preserving network interfaces when the service is destroyed. [K2 service creation and network requirements](https://docs.k2.cloud/ru/services/paas/databases/index.html#creatingdbservice)

## Disks and MongoDB settings

`root_volume` defaults to `{ type = "gp2", size = 32 }`. Set `data_volume` explicitly. Both boot and data volumes accept `gp2` or `io2`. Set each size to a multiple of 8 GiB starting at 8 GiB. For `io2`, supply integer `iops` from 100 through the smaller of `size * 50` and 50,000. Omit `iops` for `gp2`. The disk type must be available in every selected zone. The maximum size depends on the project quota. [K2 volume limits](https://docs.k2.cloud/ru/services/storage/volumes.html)

Set `auto_disk_expansion = { condition_value = 80, max_size_gb = 128 }` to enable data volume expansion. The threshold is an integer from 70 to 90 percent. The maximum must be a multiple of 8 GiB, within quota, and above the actual disk size. Terraform checks it against the configured size. When expansion is enabled, RockitCloud suppresses the reverse size difference after K2 grows the disk. If an IOPS increase needs the extra capacity added by auto-expansion, first set `data_volume.size` to the current size in K2 so the plan uses the new IOPS limit. To increase the size manually, set a value above the current disk size. [RockitCloud service arguments](https://github.com/C2Devel/terraform-provider-rockitcloud/blob/v26.2.6/docs/resources/paas_service.md)

Use a non-empty `engine_version` available in the target region. Omitted fields in `parameters` use the provider and K2 defaults.

| Field in `parameters` | Accepted values | K2 default for a new service |
| --- | --- | --- |
| `maxconns` | Integer 10–51200 | 51200 |
| `profile` | `off`, `slowOp`, `all` | K2 documents `slowOp`. The tested MongoDB 7.0.48 database reported profiling level 0 with this field omitted. |
| `slowms` | Integer 0–36000000 ms, including explicit 0 | 100 ms |
| `quiet` | Boolean. The provider sends it as `verbose` without inversion. | `false` |
| `verbositylevel` | One to five lowercase `v` characters | Level zero |
| `journal_commit_interval` | Integer 1–500 ms | 100 ms |
| `storage_engine_cache_size_gib` | Number 0.25–100000 GiB | Computed by K2 from available RAM |

On RockitCloud 26.2.6, changing only `slowms` from omitted to zero or from zero to omitted can produce an empty plan. In testing, MongoDB kept its prior threshold in both cases. Changing an explicit 200 ms to 0 worked. To verify the effective threshold, read `db.getProfilingStatus().slowms` in the target database with an account authorized to read profiling settings.

`options` accepts string values with camelCase keys or dotted camelCase paths, for example `{ "operationProfiling.slowOpSampleRate" = "0.5" }`. The module rejects the short sampling key `slowOpSampleRate` because K2 rolled back that update. Use the dedicated inputs for settings already exposed by the module. K2 determines which additional options it accepts. [MongoDB parameter reference](https://docs.k2.cloud/ru/api/paas/parameters/mongodb.html)

Enable integration with `monitoring = { monitor_by = "...", monitoring_labels = { env = "prod" } }` or `logging = { log_to = "...", logging_tags = ["mongo"] }`. Supply service IDs in the same project and VPC. Monitoring label keys allow 1–64 ASCII letters, digits, or underscores. Values can contain any ASCII characters, including spaces. The tested MongoDB 7.0.48 service also delivered fresh metrics and logs when both receivers were attached after creation. [K2 service settings](https://docs.k2.cloud/ru/services/paas/databases/settings.html#mongodb)

## Users, grants, and backups

- Declare user names in `users` and supply a sensitive `user_passwords` map with exactly those keys. Passwords must be non-empty and exclude single quotes, double quotes, backticks, and backslashes. Terraform stores the passwords in state.
- Declare databases by name in `databases`. Use `grants = { USER = ["readWrite"] }` to assign one or more of `read`, `readWrite`, `dbAdmin`, and `dbOwner` to a declared user. Names must start with a Latin letter and use at most 63 letters, digits, or underscores. Database names must be unique regardless of case. All capitalizations of `admin` are reserved for databases. The user names `admin` and `root` are reserved.
- Enable `backup_settings` with `bucket_name`, `user_login`, and `start_time` in 24-hour `HH:MM` Moscow time. `expiration_days` is an optional integer from 1 to 3650 and `notification_email` is optional. Use the login of a project user with `PaaSBackupPolicy` and bucket write access. The `aws_paas_backup_users` data source can look up eligible users. Select each database to copy with its `backup_enabled = true`. Use `backup_settings = { enabled = false }` to disable an existing schedule explicitly. [RockitCloud backup settings](https://github.com/C2Devel/terraform-provider-rockitcloud/blob/v26.2.6/docs/resources/paas_service.md#backup_settings)

The provider sends full user and database collections when they change. Removing a database from configuration can delete its data. K2 rejected changing an existing MongoDB user's password through this resource on RockitCloud 26.2.6. After a rejected password update, run a fresh plan to reconcile state and verify the original credentials. RockitCloud 26.2.6 has no argument for declarative MongoDB restore. Supplying `backup_id` or `backup_db_name` in a database definition fails validation, including their K2 spellings `backupId` and `backupDbName`. This prevents a restore request from creating an empty database. [K2 ModifyService](https://docs.k2.cloud/ru/api/paas/actions/ModifyService.html)

## Provider coverage and lifecycle

RockitCloud 26.2.6 does not expose `replica_set_name`, `tls`, `maintenance_window`, or service `tags` for this resource. The module reserves these inputs and rejects explicit values during planning. For `tags`, the default is an empty map.

| Change | Behavior on provider 26.2.6 |
| --- | --- |
| Service name, MongoDB version, HA, arbitrator, VM count, subnets, security groups, SSH key, root volume, or data volume type | Replaces the service. Review replacement plans for impact on existing databases. |
| Instance type, increasing data volume size, io2 IOPS, or automatic expansion | Provider has in-place update handlers. K2 rejects disk shrink. |
| Network interface IDs | Provider sends them at creation. The module checks the actual node attachments against requested ENIs when Terraform can read the node list. |
| MongoDB settings, integrations, backup schedule, users, or databases | Provider has update handlers. Verify resulting settings, permissions and data after applying changes. |

Import the service ID with `terraform import module.mongodb.aws_paas_service.this fm-cluster-...`. Before applying, match all database names, users, passwords, and grants, and verify the replica set name and TLS settings in K2. RockitCloud 26.2.6 leaves the MongoDB arbitrator flag unset on import. Because this field requires replacement when it changes, an import can lead to a replacement plan even for a standalone service with the matching configuration. The imported state can also omit an explicitly disabled auto-expansion block. The provider uses `ModifyServiceParameters` for MongoDB, including during some grant-only changes. That API can reset omitted settings, including settings managed only in the console. [RockitCloud service implementation](https://github.com/C2Devel/terraform-provider-rockitcloud/blob/v26.2.6/internal/service/paas/service.go) · [K2 ModifyServiceParameters](https://docs.k2.cloud/en/api/paas/actions/ModifyServiceParameters.html)

## Outputs

| Output | Value |
| --- | --- |
| `service_id`, `name`, `status` | K2 service identity and status |
| `vpc_id` | Service VPC reported by K2 |
| `endpoints` | Named address sets published by K2 |
| `instances` | Node details with reported roles, interface IDs, and addresses |
| `auto_created_security_group_ids` | IDs of the security groups created by K2 |

For high availability, use the actual addresses of data nodes and the replica set name in the client URI. For example, `mongodb://db1:27017,db2:27017,db3:27017/?replicaSet=rsmain` uses the K2 default replica set name. With an arbitrator, use the two data node addresses. The driver discovers the primary. [K2 MongoDB connection recommendations](https://docs.k2.cloud/ru/services/paas/databases/recommendations.html#mongodb)

For users provisioned through `databases`, use the target database as the authentication database. For example, add `authSource=orders` for the `orders` database. On the tested K2 service, a session authenticated to one database had the grants for that database. Open a separate session with the corresponding `authSource` to access another database.

## Local checks

Run `terraform init`, `terraform validate`, and `terraform test` in the module directory. The tests use a mock provider and do not need cloud credentials. Each example can be validated separately after initialization.
