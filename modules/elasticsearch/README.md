# RockitCloud Elasticsearch

This module manages one K2 PaaS Elasticsearch service of class `search`. K2 provisions the service nodes, disks, and internal networking. The caller supplies the network, security groups, and any integration services.

## Usage

Terraform 1.5.7 or later is required. Declare `c2devel/rockitcloud` under the local provider name `aws` in the root configuration. Pin the selected version in the root dependency lock file. The module requires RockitCloud 26.2.7 or later.

```hcl
terraform {
  required_providers {
    aws = {
      source  = "c2devel/rockitcloud"
      version = ">= 26.2.7"
    }
  }
}

provider "aws" {
  region = var.region
}

module "search" {
  source = "./modules/elasticsearch"

  name               = "catalog-search"
  engine_version     = "8.17"
  topology           = "cluster"
  node_count         = 3
  instance_type      = var.search_instance_type
  subnet_ids         = var.search_subnet_ids
  security_group_ids = var.search_security_group_ids
  ssh_key_name       = var.ssh_key_name

  data_volume         = { type = "io2", size = 128, iops = 1000 }
  auto_disk_expansion = { condition_value = 80, max_size_gb = 256 }
  password            = var.elasticsearch_password
  kibana              = { allow_anonymous = false }

  monitoring = {
    monitor_by        = var.prometheus_service_id
    monitoring_labels = { environment = "production" }
  }
}
```

Set credentials through the environment or a shared profile. Select the instance type and engine version from the regional K2 catalog.

## Examples

| Example | Topology | Network |
| --- | --- | --- |
| [Standalone](examples/standalone) | One Elasticsearch node | One existing subnet |
| [Arbitrator](examples/arbitrator) | Two data nodes and one voting arbitrator | One existing subnet or three subnets in distinct zones |
| [Cluster](examples/cluster) | Three to nine Elasticsearch nodes | One existing subnet or three subnets in distinct zones |

Run `terraform init` and `terraform plan` from the selected example directory. Supply the region, subnet and security group IDs, instance type, and service password as input variables. K2 creates the service network interfaces in the selected subnets. The arbitrator and cluster examples enable Kibana with password authentication. The cluster example defaults to three nodes and accepts an explicit `node_count` up to nine.

## Topology and network

| `topology` | Nodes | Subnets |
| --- | --- | --- |
| `standalone` (default) | One node | One subnet |
| `arbitrator` | Two full nodes and one voting arbitrator | One subnet or three subnets in distinct zones |
| `cluster` | Three to nine full nodes, defaulting to three | One subnet or three subnets in distinct zones |

Supply `subnet_ids` and at least one existing `security_group_ids` entry in the same VPC. K2 creates the network interfaces. Set `node_count` only for `cluster`. K2 warns about loss of quorum with four full nodes.

IDs must be unique within each list. The list lengths must be known during planning. Terraform can defer lookups when individual IDs are known only after apply.

The VPC needs an internet gateway, a NAT gateway, and a default route for outbound access from the selected subnets. The caller manages these routes and security group rules for client access. See the [K2 Elasticsearch wizard](https://docs.k2.cloud/ru/services/paas/searching/index.html#creatingelasticsearch).

To reuse pre-created ENIs, pass `network_interface_ids` in place of `subnet_ids`.
Supply one free ENI per node, including the arbitrator, in the same VPC as the security groups.

On destroy, K2 deletes interfaces created for the service through `subnet_ids` and retains interfaces supplied through `network_interface_ids` by default. Set `delete_interfaces_on_destroy` to `true` or `false` to override this behavior. To change cleanup behavior for an existing service, review and apply the flag change before destroying the service.

## Disks and engine settings

- `data_volume` is required. `root_volume` defaults to `{ type = "gp2", size = 32 }`. Both use positive integer sizes in GiB. Supply positive integer `iops` for `io2` and omit IOPS for other types. Check type availability in each selected zone.
- `auto_disk_expansion` enables data disk growth when set. Use an integer `condition_value` from 70 to 90 and a `max_size_gb` in multiples of 8 GiB above the initial size and within quota. K2 excludes `nv1` from automatic expansion. To disable growth, omit the object or set it to `null`. The module rejects `enabled = false` inside the object.
- `password` accepts 8 to 128 characters and is stored in Terraform state. A stable generated password such as the result of `random_password` with `length = 32` and `special = false` can be passed by the caller.
- `monitoring` takes `monitor_by` with a Prometheus service ID and optional `monitoring_labels`. `logging` takes `log_to` with an ELK service ID and optional `logging_tags`. The receivers must be in the same project and VPC.

| `kibana` | `password` | Access |
| --- | --- | --- |
| Omitted | Optional | Kibana is disabled. |
| `{}` | Omitted | K2 defaults to anonymous access. |
| `{}` or `{ allow_anonymous = false }` | Set | Kibana requires authentication. |
| `{ allow_anonymous = true }` | Set | Kibana allows anonymous access with `viewer` by default. Set `anonymous_role = "editor"` to select `editor`. |

Explicit Kibana access settings require a password. An explicit role requires `allow_anonymous = true`. The provider represents `anonymousRole` as a string. On Elasticsearch 7.17.29, the anonymous viewer session could read a dashboard and received HTTP 403 when saving a copy. On 8.17 the anonymous editor session could save changes.

### Advanced Elasticsearch options

Use the native setting name for your Elasticsearch version as the key. In HCL, quote dotted keys and pass all values as strings, including numbers and booleans. The module and RockitCloud forward the keys unchanged. For example, add this argument to the module call:

```hcl
options = {
  "search.max_buckets" = "32768"
}
```

With RockitCloud 26.2.7 and Elasticsearch 8.17, this key worked at creation and could be changed in place to `"49152"`. Removing the key restored the default of `65536` and produced an empty subsequent plan. The provider documentation describes a camelCase convention, but Elasticsearch received `searchMaxBuckets` literally during testing and failed to start with an unknown-setting error. Check that the setting is supported by your Elasticsearch version. [Elasticsearch search settings](https://www.elastic.co/docs/reference/elasticsearch/configuration-reference/search-settings)

After applying, check the effective value through Elasticsearch. Set `ES_URL` to an address from the `endpoints` output. This example prompts for the password of the test user `elastic`.

```bash
curl -fsS --user elastic \
  "$ES_URL/_cluster/settings?include_defaults=true&flat_settings=true&pretty" \
  | grep -F '"search.max_buckets"'
```

## Provider limits and updates

RockitCloud 26.2.7 lacks module support for `load_balancers.internal`, `load_balancers.external`, `maintenance_window`, `tags` (including `Name`), and `arbitrator_instance_type`. Setting any of these inputs produces a validation error. K2 selects the arbitrator instance type when the topology includes one.

Changing the service name, topology, node count, engine version, password, Kibana settings, subnets, user-supplied security groups, the SSH key, the root volume, or the data volume type can replace the service and its disks. Review the replacement plan and prepare snapshots before applying. K2 registers snapshot repositories in S3, while Elasticsearch manages snapshots and their lifecycle. K2 supports growing the data volume. Review the next plan after automatic growth. Live tests confirmed in-place changes to instance type, data volume size and IOPS, expansion, monitoring labels and logging tags. The provider also plans option changes in place. Actual support depends on the option.


## Outputs

| Name | Value |
| --- | --- |
| `service_id`, `name`, `status` | K2 service identity and status |
| `vpc_id` | VPC ID returned by K2 |
| `auto_created_security_group_ids` | Set of security groups created by K2 |
| `endpoints` | Endpoint name to address set, including Kibana when published by K2 |
| `instances` | VM ID to instance ID, ENI ID, role, private IP, and status |

## Tests

With Terraform 1.7 or later, run `terraform init`, `terraform validate`, and `terraform test` from this module directory. The mock tests use the provider schema and run without K2 credentials. The live runs used RockitCloud 26.2.7 and covered standalone, arbitrator and full-node clusters, including five caller-owned interfaces across three zones.
