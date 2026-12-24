# RockitCloud RabbitMQ

This module provisions one managed RabbitMQ broker on K2 with
`aws_paas_service.this`. K2 creates the broker VMs, disks, and service security
groups. Configure queues, virtual hosts, application permissions, and policies
on the running broker.

## Usage

**Automatic disk expansion is disabled by default (`auto_disk_expansion = false`).**
The following example explicitly enables it and sets a 256 GiB limit.

```hcl
module "rabbitmq" {
  source = "./modules/rabbitmq"

  name               = "orders-rmq"
  engine_version     = var.rabbitmq_version
  node_count         = 3
  instance_type      = var.broker_instance_type
  subnet_ids         = var.broker_subnet_ids
  security_group_ids = var.broker_security_group_ids
  ssh_key_name       = var.ssh_key_name
  password           = var.rabbitmq_admin_password

  data_volume                  = { type = "gp2", size = 64 }
  auto_disk_expansion          = true
  auto_disk_expansion_settings = { condition_value = 80, max_size_gb = 256 }

  monitoring = "enabled"
  monitoring_settings = {
    monitor_by        = var.prometheus_service_id
    monitoring_labels = { application = "orders" }
  }
  logging = "enabled"
  logging_settings = {
    log_to       = var.elk_service_id
    logging_tags = ["orders"]
  }
}
```

Use Terraform `>= 1.5.7` and `c2devel/rockitcloud >= 26.2.7`.
Configure the provider region and credentials in the root project and retain
its dependency lock file. Choose the engine version and instance type from
the K2 regional catalog.

## Examples

| Example | Master nodes | Existing network |
| --- | --- | --- |
| [Standalone](examples/standalone) | 1 | Set `subnet_id` to one subnet ID. |
| [Cluster](examples/cluster) | 3 to 9, default 3 | Set `subnet_ids` to a list of one subnet or three subnets in distinct availability zones. |

Both examples use RabbitMQ 4.2 and a 64 GiB `gp2` data volume per node.
Both leave automatic disk expansion disabled.
From the example directory, run `terraform init` and `terraform plan`.
Supply `region`, `instance_type`, `security_group_ids` and the subnet input
above. Pass the admin password through `TF_VAR_rabbitmq_password`.
Set `ssh_key_name` if you need SSH access.

Choose the cluster size before deployment, for example `node_count = 5`.
**Changing the node count replaces the broker and deletes its queues.**
Both examples return `service_id`, `endpoints` and `instances`.

## Network and topology

Supply either `subnet_ids` or `network_interface_ids`, plus at least one
`security_group_ids` entry. The network resources must belong to one VPC. That
VPC needs an internet gateway, a NAT gateway, and routes for outbound internet
access from the selected subnets. Configure the supplied security groups for
AMQP clients on TCP 5672 and Management UI administrators on TCP 15672.

| Placement | One node | HA, 3 to 9 nodes |
| --- | --- | --- |
| Subnets | One subnet. This is the default when `node_count` is omitted. | Set `node_count` and supply one subnet or three subnets in distinct availability zones. |
| Existing ENIs | One ENI. | Supply one ENI per node in one zone or across three zones with counts differing by at most one, such as 2/2/1 for five nodes. |

With ENI placement, `node_count` defaults to the length of the list. An
explicit value must match that length. Each ENI must be available to attach
when the broker is created. Terraform can defer individual IDs until apply
when the lengths of the input lists are known at plan time. Use an odd node
count when designing for quorum. Four nodes are supported.

With subnet placement, K2 deletes the interfaces it creates on destroy.
With ENI placement, the module keeps the supplied interfaces by default.
An explicit `delete_interfaces_on_destroy = true` also deletes supplied
interfaces. Set it to `false` to retain K2-created interfaces for reuse.

For replicated queues, declare a quorum queue in RabbitMQ. On a three-zone
cluster with three replicas, stopping the leader's RabbitMQ application
triggered a new leader election. Clients on the two remaining nodes read
the confirmed message and exchanged a new one. All three replicas came
back online when the application restarted.

## Disks, credentials and integrations

- `data_volume` is required. `root_volume` defaults to 32 GiB of `gp2`.
  The module accepts `gp2` and `io2` for both volumes. K2 rejected a boot
  volume of type `st2` in the RabbitMQ deployment test. Specify positive
  integer IOPS for `io2`, for example
  `data_volume = { type = "io2", size = 64, iops = 1000 }`.
  Omit IOPS for `gp2`.
- Omit `auto_disk_expansion` or set it to `false` to keep automatic disk
  expansion disabled. Only `auto_disk_expansion = true` enables it.
  The `auto_disk_expansion_settings` object accepts `condition_value` and
  `max_size_gb` only. Terraform ignores a nested `enabled` field.
  When enabled, the default threshold is 80% and the default maximum
  allows one 20% increase from the configured
  size, rounded up to a multiple of 8 GiB (64 GiB → 80 GiB).
  Override either value with `auto_disk_expansion_settings`. The threshold
  must be an integer from 70 to 90 and the maximum must exceed the data
  volume size, be a multiple of 8 GiB, and fit the project quota.
  When disabling expansion after automatic growth, set `data_volume.size`
  to the current size in the same change. For example, after K2 grew an
  80 GiB disk to 96 GiB, the plan stayed empty with expansion active and
  80 GiB configured. Setting the size to 96 GiB and the switch to `false`
  kept the grown disk and produced an empty follow-up plan.
- Supply the sensitive `password` for the `admin` account. It must have at
  least 8 characters and at most 32 UTF-8 bytes. The prohibited characters
  are hyphen, vertical bar, square brackets, single quote, double quote,
  backtick, semicolon, and backslash. For automatic generation, a
  `random_password` of length 32 with `special = false` works. Terraform
  stores the password in state.
- Set `monitoring = "enabled"` with `monitoring_settings.monitor_by` for
  Prometheus, or `logging = "enabled"` with `logging_settings.log_to` for
  ELK. Each switch defaults to `"disabled"` when omitted. Set it
  explicitly to `"disabled"` to keep the corresponding settings for later
  use. The receivers must belong to the same project and VPC as the
  broker. Prometheus label keys accept 1 to 64 ASCII letters, digits or
  underscores. Label values must be ASCII. Each ELK tag must be 1 to 256
  UTF-8 bytes long. To clear custom labels or tags while keeping delivery
  active, keep the receiver ID and set `monitoring_labels = {}` or
  `logging_tags = []`.
  To migrate an existing module call, move its previous `monitoring` or
  `logging` object to the corresponding `_settings` input and set the
  switch to `"enabled"`.

## RabbitMQ options

Pass a flat map of native RabbitMQ keys and string values. Quote keys containing dots.

```hcl
options = {
  heartbeat               = "75"
  consumer_timeout        = "1200000"
  "management.rates_mode" = "none"
}
```

Changing `"management.rates_mode"` to `"detailed"` and then removing that
key restored the broker's default `basic` mode. Check `rates_mode` in
`GET /api/overview` after the update. Earlier K2 environments rolled back
some option updates even though Terraform state initially contained the
requested value. After a rollback, refresh the plan and check the effective
broker settings before retrying.

## Changes and import

| Change | Behavior on RockitCloud 26.2.7 |
| --- | --- |
| Name, RabbitMQ version, HA mode, node count, subnets, security groups, SSH key, root volume or data volume type | Replaces the broker. A replacement deletes the old broker and its queues. |
| Instance type, data volume growth, `data_volume.iops` for `io2`, or automatic expansion | Updates the service in place. When auto expansion is enabled, the provider suppresses drift after an automatic increase. For manual growth, specify more than the current size. |
| Password, monitoring, logging, or `options` | Updates RabbitMQ parameters through the provider. Verify access after password rotation and effective settings after removing options. |
| Different ENIs at the same node count | The provider selects ENIs at creation. The module checks the actual attachments. Swapping one ENI on a five-node cluster failed this check at plan time. Plan an ENI migration separately. |

To adopt an existing broker, configure the module to match the service and
import it by ID, for example
`terraform import module.rabbitmq.aws_paas_service.this fm-cluster-xxxxxxxx`.
Review the first plan before applying it.

| Field | Expected value for a broker created with subnets |
| --- | --- |
| `databases_managed_externally` | `false` |
| `users_managed_externally` | `false` |
| `delete_interfaces_on_destroy` | `true` by default. Check the intended policy, especially for supplied ENIs. |

## Outputs

| Output | Value |
| --- | --- |
| `service_id`, `name`, `status`, `vpc_id` | Service identity, status, and VPC reported by K2 |
| `auto_created_security_group_ids` | Security groups created by K2 |
| `endpoints` | Map of endpoint names to sets of address strings supplied by K2 |
| `instances` | Map keyed by VM ID with `instance_id`, `interface_id`, `role`, `private_ip`, and `status` |

Use the names published by K2. The tested broker returned AMQP addresses
under `endpoints["RabbitMQ"]`. Management access uses TCP 15672 on the node IP.

## Testing

The local mock tests require Terraform 1.7 or later. From the repository
root, initialize the module before running the tests.

```bash
cd modules/rabbitmq
terraform init -backend=false
terraform test
```

## References

[K2 RabbitMQ guide](https://docs.k2.cloud/ru/services/paas/broker/index.html#rabbitmq) ·
[RockitCloud resource reference](https://github.com/C2Devel/terraform-provider-rockitcloud/blob/v26.2.7/docs/resources/paas_service.md)
