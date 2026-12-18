# K2 managed ELK

One `aws_paas_service.this` manages Elasticsearch, Logstash and Kibana as a single K2 logging service. K2 manages the VMs, service security groups and the built-in Beats pipeline.

Use Terraform >= 1.5.7 and `c2devel/rockitcloud` >= 26.3.0 under the local provider name `aws`. Configure the region and credentials in the calling project. See the [standalone](examples/standalone/main.tf), [arbitrator](examples/arbitrator/main.tf) and [cluster](examples/cluster/main.tf) examples.

## Usage

This example uses an existing network and a sensitive password variable in the repository root.

```hcl
module "elk" {
  source = "./modules/elk"

  name               = "platform-logs"
  engine_version     = "8.17"
  instance_type      = var.elk_instance_type
  topology           = "cluster"
  subnet_ids         = var.elk_subnet_ids
  security_group_ids = var.elk_security_group_ids
  ssh_key_name       = var.ssh_key_name

  password            = var.elk_password
  allow_anonymous     = false
  data_volume         = { size = 128 }
  auto_disk_expansion = { condition_value = 80, max_size_gb = 256 }
  monitoring = {
    monitor_by        = var.prometheus_service_id
    monitoring_labels = { team = "platform" }
  }
}
```

Choose a unique 3–20 character name using lowercase Latin letters, digits, dots and hyphens with alphanumeric ends. Check the regional catalog for the Elasticsearch version, VM profile and disk availability in each selected zone. The SSH key is optional.

ELK nodes require an instance type with at least 2 vCPUs and 8 GiB of RAM. Select a type that meets both limits in the K2 catalog for the deployment zone. The `c5.2large` type was used successfully on the ELK test stand. K2 checks compatibility when creating and resizing the service.

## Access to Kibana and Elasticsearch

**For authenticated access, supply a password and set `allow_anonymous = false`.** Restrict both APIs to trusted clients. K2 exposes a single anonymous access setting for the stack.

| Inputs | Observed behavior in K2 |
|---|---|
| Omit `password`, `allow_anonymous` and `anonymous_role` | Kibana allowed anonymous reads on standalone ELK 8.17. |
| Supply a password and omit `allow_anonymous` or set it to `false` | Authentication is required by default. The three-node deployment returned HTTP 401 for a direct document read with missing or invalid credentials and HTTP 200 with valid credentials. |
| Supply a password and set `allow_anonymous = true` | The default guest role is `viewer`. In Kibana 7.17 the guest could open a dashboard and received HTTP 403 when saving a copy. |
| Also set `anonymous_role = "editor"` | Guests could save dashboard changes. In two ELK 8.17 deployments, **Elasticsearch also returned the document directly without credentials**. It identified the caller as `_anonymous` with role `editor`. Direct anonymous writes were not tested. |

The password for `elastic` must be 8–128 characters. See [input validation](variables.tf) for excluded characters. A stable `random_password` in the caller with length 32 and special characters disabled is suitable. Protect state and saved plans, which contain the secret.

## Placement

Supply exactly one of `subnet_ids` and `network_interface_ids`, plus at least one existing security group. All IDs must be unique within each list and belong to one VPC. List lengths must be known during planning. Individual IDs may be computed.

| Topology | Masters | Subnets | Existing ENIs |
|---|---:|---:|---:|
| `standalone` (default) | 1 | 1 | 1 |
| `arbitrator` | 2 plus an arbitrator | 1 or 3 | 3 |
| `cluster` | 3–9 | 1 or 3 | One per master |

Only `cluster` accepts `node_count`. With subnets the default is three. With existing interfaces the list length determines the cluster size at plan time. An explicit count must match the ENI count. Prefer an odd number of masters for quorum. Three subnets must span three zones. Place ENIs in one zone or distribute them across three zones with counts differing by at most one.

ENIs must be free at creation. The module checks the reported attachments after creation. By default K2 deletes only interfaces it created. Setting `delete_interfaces_on_destroy = true` also deletes supplied ENIs on destruction.

Provide an internet gateway, NAT gateway and default routes through NAT. If provisioning the network together with ELK, make the module depend on completed routes and route table associations. Manage security group rules in the caller. Restrict Beats (TCP 5044), Elasticsearch (9200) and Kibana (5601) to trusted clients and verify actual addresses in K2.

## Storage and settings

- `data_volume.size` is required in GiB. Both `root_volume.type` and `data_volume.type` accept only `gp2` (default) and `io2`. The boot volume defaults to 32 GiB. Set positive integer `iops` only for `io2`, where it is required. K2 determines supported sizes, IOPS and quotas.
- Omit `auto_disk_expansion` to disable growth. Use a threshold of 70–90 percent and a maximum above the current size in multiples of 8 GiB. After automatic growth, reconcile the configured size with the actual disk before disabling growth. Shrinking is unsupported.
- Optional `monitoring.monitor_by` identifies Prometheus in the same project and VPC. Label keys accept 1–64 ASCII letters, digits and underscores. Values must be ASCII.
- `options` forwards string values and preserves key spelling. Dedicated service parameters are reserved. Verify effective values in K2.
- RockitCloud 26.3.0 lacks independent arbitrator sizing, load balancers, maintenance scheduling and service tags. The module rejects `arbitrator_instance_type`, enabled `load_balancers.internal` or `.external`, `maintenance_window` and nonempty `tags` (including `Name`).

## Connecting producers

To send logs from the [Kafka module](../kafka), configure the producer in the same project and VPC.

```hcl
logging = "enabled"
logging_settings = {
  log_to       = module.elk.service_id
  logging_tags = ["orders"]
}
```

The built-in Beats pipeline handles standard ingestion. For custom processing, manage `aws_paas_logstash_pipeline` separately with `service_id = module.elk.service_id`. A one-line filter was created, updated and removed on a standalone deployment. Updating the filter preserved both IDs and previously indexed events. Manage snapshot repositories separately after creation.

### Choosing an endpoint

| Output | Use |
|---|---|
| `logstash_beats_addresses` | Filebeat `output.logstash.hosts`. Published Logstash addresses take priority. If K2 omits Logstash on a standalone service, this output uses the single VM's private IP on TCP 5044. It stays empty if there is no usable IP or an HA deployment has no published Logstash endpoint. |
| `elasticsearch_endpoints`, `logstash_endpoints`, `kibana_endpoints` | Sorted, unique addresses published for each component across the service and its VMs. These outputs exclude the arbitrator. |
| `endpoints`, `instances` | Service addresses grouped by original name and a VM map keyed by ID. The map includes the arbitrator, ENIs, IPs, roles, status and per-VM endpoints. |
| `service_id`, `name`, `status`, `vpc_id`, `auto_created_security_group_ids` | Identify the service and inspect placement and service-managed security groups. |

The module matches component names case-insensitively and keeps the original address strings. It ignores blank addresses and compares the arbitrator's IP, hostname and endpoint hosts across ports, schemes, paths and trailing DNS dots. Descriptive VM labels containing spaces do not count as hostnames.

## Changes and import

**Replacement can destroy all indices.** Plan data migration, test recovery and reconnect producers to the new ID. Preserving ENIs only preserves addresses.

### Changes that replace the service

Live plans with RockitCloud 26.3.0 showed replacement for the following changes. Increasing a cluster from three to five nodes also planned replacement.

| Change | Fields marked `forces replacement` |
| --- | --- |
| Service name | `name` |
| Topology or node count | `high_availability`, `arbitrator_required`, `instance_qty` |
| Subnets, security groups or SSH key | `subnet_ids`, `security_group_ids`, `ssh_key_name` |
| Boot disk size or data disk type | `root_volume.size`, `data_volume.type` |
| ELK version or advanced options | `elk.version`, `elk.options` |
| Password, anonymous access or anonymous role | `elk.password`, `elk.allow_anonymous`, `elk.anonymous_role` |

VM sizing, data disk growth, data disk io2 IOPS, automatic expansion settings and monitoring support in-place updates. To check IOPS drift, change the setting on the PaaS service. A change on the underlying disk alone was invisible to the service plan. In the growth test, the data volume expanded from 80 to 96 GiB and the plan stayed empty with automatic expansion enabled.

Reordering the same five ENIs and specifying the matching `node_count` produced an empty plan. Substituting an ENI on an existing service failed the attachment check. Plan a migration if you need different interfaces.

### Import

To import, reproduce the actual configuration in an isolated state and run `terraform import module.elk.aws_paas_service.this fm-cluster-EXAMPLE`. Review the first plan before applying it.

**Stop if the first plan proposes an unexpected replacement.** 

The provider must reconstruct the flag on read. Review credentials and options separately because K2 may omit them from the response. Ignoring these fields would also hide intended topology and configuration changes.

## Local checks

With Terraform >= 1.7, run `terraform init -backend=false`, `terraform validate` and `terraform test` here. Tests use a mock provider. Live results with Terraform 1.12.1, RockitCloud 26.3.0 and ELK 7.17 or 8.17. Kibana checks used the API. 
