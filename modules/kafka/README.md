# Kafka PaaS on K2 Cloud

This module creates one K2 PaaS Kafka service with KRaft coordinators. It requires Terraform >= 1.5.7 and `c2devel/rockitcloud >= 26.2.7` under the local provider name `aws`. Configure the provider, region, and dependency lock file in the calling project.

## Usage

```hcl
module "kafka" {
  source = "./modules/kafka"

  name               = "orders-kafka"
  engine_version     = "3.7.0"
  topology           = "dedicated"
  broker_count       = 3
  subnet_ids         = var.kafka_subnet_ids
  security_group_ids = var.kafka_security_group_ids
  ssh_key_name       = var.ssh_key_name

  instance_type = var.broker_instance_type
  data_volume   = { type = "gp2", size = 128 }
  coordinator = {
    instance_type = var.coordinator_instance_type
    data_volume   = { type = "gp2", size = 32 }
  }
}

resource "aws_paas_kafka_topic" "orders" {
  service_id         = module.kafka.service_id
  name               = "orders"
  partitions         = 3
  replication_factor = 3
}
```

For a single broker, omit `topology`, `broker_count`, and `coordinator` and provide one subnet. Topics are optional resources in the calling project.

## Examples

- [Standalone](examples/standalone/) — one combined broker/coordinator.
- [Combined HA](examples/combined/) — three combined nodes by default, with a configurable broker count.
- [Dedicated coordinators](examples/dedicated/) — brokers and three dedicated coordinators on subnets or existing ENIs.

[Setup and deployment instructions](examples/README.md)

## Topology and placement

| Topology | Brokers | Total VMs | Required coordinator profile |
|---|---:|---:|---|
| `combined` (default) | 1 | 1 | Omit `coordinator` |
| `combined` | 3–9 | Broker count | Omit `coordinator` |
| `dedicated` | 3–9 | Broker count + 3 | Set `coordinator` |

With `subnet_ids`, the broker count defaults to one for combined topology and three for dedicated topology. Place an HA cluster in one subnet or three subnets in distinct availability zones. Four combined nodes are allowed, although four coordinators tolerate only one coordinator failure, the same as three.

With `network_interface_ids`, supply one available ENI per VM. Terraform infers the broker count from the number of ENIs when `broker_count` is omitted. Use one zone or three zones with a difference of at most one ENI between zones. By default, Terraform retains supplied ENIs and requests deletion of K2-created interfaces on destroy. Use `delete_interfaces_on_destroy` to override this behavior.

Supply unique IDs and one or more `security_group_ids` in the same VPC as the subnets or interfaces. The input list lengths must be known during planning. Individual IDs may be computed during apply. The selected VPC needs an internet gateway and a NAT gateway, and the service subnets need their default route through NAT. If the calling project also creates the network, make the module depend on the ready routes. Check that the selected instance and volume types are available in each zone.

## Disks and integrations

K2 PaaS supports `gp2` and `io2` for boot and data volumes on brokers and dedicated coordinators. Use `gp2` unless the workload requires provisioned IOPS. Boot volumes default independently to 32 GiB of `gp2`. Data volumes start at 8 GiB and grow in multiples of 8 GiB.

Set `iops` only for `io2` volumes. K2 requires an integer from 100 to 50,000 and allows at most 50 IOPS per GiB of volume size. For example, a 16 GiB `io2` volume supports up to 800 IOPS. The module checks both limits during planning against the configured size of each disk. After automatic growth, update the configured size to the observed size when requesting IOPS that require the larger disk.

Auto expansion is off by default. When enabled with `auto_disk_expansion = true`, the default threshold is 80% and the default maximum is 120% of the broker data disk size rounded up to a multiple of 8 GiB. You can set `auto_disk_expansion_settings.condition_value` to an integer from 70 to 90 and `max_size_gb` to a multiple of 8 greater than the broker disk size. K2 applies its project quota. The provider sends one policy for the service. Its effect on dedicated coordinator disks still needs confirmation against K2.

For Prometheus, set `monitoring = "enabled"` and supply `monitoring_settings.monitor_by` with optional `monitoring_labels`. For ELK, set `logging = "enabled"` and supply `logging_settings.log_to` with optional `logging_tags`. The receiver services must belong to the same project and VPC. Enable logging during service creation when agents are required.

RockitCloud 26.2.7 accepts Kafka versions 3.6.1 and 3.7.0. Pass option keys in the spelling used by K2 for the effective Kafka setting. The module preserves the spelling, including dots, and the provider schema accepts string values. On Kafka 3.7.0 the broker applied `log.retention.hours = "200"`, `auto.create.topics.enable = "true"`, and `compression.type = "gzip"`. Removing the keys restored the original settings. K2 also stored `logRetentionHours`, but the effective retention stayed unchanged. Verify new options with the Kafka Admin API. [Kafka parameters](https://docs.k2.cloud/en/api/paas/parameters/kafka.html)

## Connecting to Kafka

| Output | Value |
|---|---|
| `service_id`, `name`, `status`, `vpc_id` | Service identity and status |
| `auto_created_security_group_ids` | Security groups created by K2 |
| `endpoints` | Address sets grouped by service endpoint name |
| `instances` | Instances keyed by VM ID with ENI ID, role, private IP, and status |
| `bootstrap_servers` | Sorted distinct Kafka client addresses published for broker instances, including combined nodes |

For K2 instances with the `node` role, the module compares the instance roles with `nodes.main.role`, ignoring case, surrounding whitespace and role order. The `instances` output preserves the original role string. Dedicated coordinators are excluded from `bootstrap_servers`.

The module selects endpoints from broker instances by Kafka client name or the documented client port 9092. It returns bare `host:port` addresses, preserving DNS names.

## Changes and import

RockitCloud 26.2.7 replaces the service when changing its name, Kafka version, HA or role configuration, broker count, dedicated coordinator profile, subnets, security groups, SSH key, broker boot disk, or broker data disk type. Replacement deletes the old cluster and its data.

Changes to broker instance type, data disk growth and `io2` IOPS, expansion policy, monitoring, logging, and options are handled as updates by the provider. Review the plan before applying and verify settings in K2 after updates. The provider does not implement reattaching nodes to a different set of supplied ENIs. The module checks the reported ENIs against the requested set.

To import, describe the existing topology, volumes, and network selection, then run `terraform import module.kafka.aws_paas_service.this SERVICE_ID` and review the plan. With 26.2.7, the first plan after importing subnet-based profiles A and B set three local flags: `databases_managed_externally=false`, `users_managed_externally=false`, and `delete_interfaces_on_destroy=true`. These plans showed one in-place change. The profile with existing ENIs and `delete_interfaces_on_destroy=false` had an empty first plan. Review the ENI deletion policy before accepting any import diff.

## Local checks

With the RockitCloud provider installed, run `terraform validate` and `terraform test` from this directory. The mock tests require Terraform >= 1.7 and do not call K2.
