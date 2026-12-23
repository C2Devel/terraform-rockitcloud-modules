# Prometheus on K2 Cloud

One `aws_paas_service.this` runs Prometheus, Alertmanager and Grafana on a single VM. All three applications share the service ID, lifecycle and downtime. The module sets `high_availability = false` and uses the `monitoring` class.

Use Terraform `>= 1.5.7` and `c2devel/rockitcloud >= 26.3.0` under the local provider name `aws`. Configure the region and credentials in the calling project using a shared profile or environment variables.

This module rejects a schedule or any user tag, including `Name`. K2 handles maintenance at any time. The module has no load balancer inputs.

## Usage

From a project next to the repository, using an existing subnet and security groups:

```hcl
terraform {
  required_providers {
    aws = {
      source  = "c2devel/rockitcloud"
      version = ">= 26.3.0"
    }
  }
}

provider "aws" {
  region = var.region
}

module "prometheus" {
  source = "../terraform-rockitcloud-modules/modules/prometheus"

  name               = "prom-platform"
  instance_type      = var.instance_type
  vpc_id             = var.vpc_id
  subnet_ids         = [var.subnet_id]
  security_group_ids = var.security_group_ids
  ssh_key_name       = var.ssh_key_name

  data_volume = { size = 64 }
  auto_disk_expansion = {
    max_size_gb     = 128
    condition_value = 80
  }
}
```

See the complete examples for [a subnet with automatic growth](examples/subnet/main.tf) and [an existing ENI with io2 and Remote Write](examples/eni/main.tf).

## Network and access

Provide exactly one subnet or one available network interface (ENI). All security groups and the selected subnet or ENI must share one VPC. The module reads these resources by ID. The list lengths must be known during planning, although individual IDs may be computed during apply. K2 adds its own service security group.

The VPC needs internet and NAT gateways. The selected subnet needs internet access through NAT. For a new network, make the module depend on the default route and the route table association.

**Restrict inbound HTTP access before creation.** Prometheus (TCP 9090) and Alertmanager (TCP 9093) have no login. Allow only trusted clients, including authorized Remote Write senders. Restrict Grafana (TCP 3000) and change its initial password on first login. Allow outbound traffic to exporters and notification destinations. The caller manages all user security group rules.

The module sets the ENI deletion policy from the network input unless you explicitly override it. A supplied ENI must be free at creation. The module checks the actual ENI ID after creation and on later plans.

| Network input | Default `delete_interfaces_on_destroy` | Observed on destroy |
| --- | --- | --- |
| `subnet_ids` | `true` | K2 removed the ENI created for the service. |
| `network_interface_ids` | `false` | K2 released the ENI with its original IP, subnet and security groups. |

**Explicit `true` can delete an ENI you supplied.** Check ownership and the stored policy before replacement or destruction, especially [after import](#import).

## Inputs

| Input | Default | Description |
| --- | --- | --- |
| `name` | Required | Unique technical name, 3–20 lowercase Latin letters, digits, dots or hyphens. Start with a letter. Each dot-separated part must start and end with a letter or digit. |
| `instance_type` | Required | VM type available in the selected zone. |
| `vpc_id` | `null` | Expected VPC ID, checked against network and security group lookups. |
| `subnet_ids` | `[]` | Single subnet ID when using subnet placement. |
| `network_interface_ids` | `[]` | Single ENI ID when retaining an existing private IP. |
| `security_group_ids` | Required | Non-empty list of unique user security group IDs. |
| `delete_interfaces_on_destroy` | `null` | Override the deletion policy described above. |
| `ssh_key_name` | `null` | Existing SSH key pair name. |
| `root_volume` | `{ size = 32, type = "gp2" }` | Boot disk. |
| `data_volume` | Required | Data disk. Both disks use `size` in GiB and optional `type` and `iops`. |
| `auto_disk_expansion` | `null` | Set `condition_value` and `max_size_gb` to enable growth. Omit the object to disable it. |
| `remote_write_receiver` | `false` | Accept incoming Remote Write metrics. Requires environment `paas_v4_0` or later. |
| `maintenance_window` | `null` | Reserved object with `day_of_week` and `hour`. Leave unset. |
| `tags` | `{}` | Reserved map of service tags. Leave empty. |

### Disk growth

Both volumes accept only `gp2` and `io2`. Use a positive integer size in GiB. Omit IOPS for `gp2` (the default). For `io2`, supply a positive integer IOPS value for each such disk. Check regional availability, quotas and disk limits before applying.

Automatic growth requires `common:auto_disk_expansion`. The threshold must be an integer from 70 to 90 percent. The maximum must exceed the configured data disk size and be a multiple of 8 GiB. After ten minutes at the threshold K2 grows the disk by about 20%, rounding up to 8 GiB increments. Growth is irreversible and stops at the limit.

While the policy is enabled the provider can suppress differences from a smaller configured size. In a K2 test the disk grew from 40 to 48 GiB. The plan updated the caller's `data_volume_size_gb` output without resizing the resource. Check `DescribeService` for the actual size. To disable growth, set `data_volume.size` to that size and remove `auto_disk_expansion` in the same change. The module rejects `enabled = false` inside the object. At the limit either raise the maximum or remove the policy.

## Outputs and integrations

| Output | Value |
| --- | --- |
| `service_id`, `name`, `status`, `vpc_id` | Service identity, current state and actual VPC. |
| `environment_version`, `supported_features` | K2 environment and available capabilities. |
| `auto_created_security_group_ids` | Security groups added by K2. |
| `instances` | Map keyed by VM ID with instance and interface IDs, role, private IP, status and per-VM endpoints. |
| `endpoints` | Map of K2 endpoint names to sets of addresses. Duplicate names are merged and address strings are preserved. |
| `prometheus_endpoints`, `alertmanager_endpoints`, `grafana_endpoints` | Sorted lists of unique addresses published for each component on the service or its VM. |
| `data_volume_size_gb`, `auto_disk_expansion_status` | Provider-reported size in GiB and policy status, or a null status when absent. |

Use the component outputs for clients. They match component names case-insensitively, skip blank addresses and preserve the published scheme, host and port. K2 can publish an address only on the VM. If neither source lists a component, its output is an empty list. Inspect `endpoints` and `instances` for the original names and addresses.

To connect [ELK](../elk) in the same project and VPC, pass this argument to the ELK module:

```hcl
monitoring = {
  monitor_by        = module.prometheus.service_id
  monitoring_labels = { team = "platform" }
}
```

The `paas_name` metric label identifies the monitored service. After disconnecting a source, allow several scrape intervals and check the last sample timestamp. Historical samples remain queryable.

For an external exporter, define a scrape job in the caller. Use a name starting with a Latin letter followed by letters or digits. RockitCloud 26.3.0 rejects hyphens.

```hcl
resource "aws_paas_prometheus_scrape_job" "probe" {
  service_id = module.prometheus.service_id
  name       = "tfpromprobe"
  targets    = [var.exporter_address]
  labels     = { team = "platform" }
}
```

Set `var.exporter_address` to `host:port`. If the target times out, check the exporter's security group and host firewall for traffic from the Prometheus VM. Manage notification channels and routes separately with `aws_paas_prometheus_notification_channel` and `aws_paas_prometheus_route`.

## Local checks

Use Terraform 1.7 or later for tests with mock providers. Run from this directory:

```shell
terraform init -backend=false
terraform fmt -check -recursive
terraform validate
terraform test
```

Tests use simulated provider responses. Regional acceptance, service readiness, metric retention and actual ENI deletion behavior require a K2 deployment.
