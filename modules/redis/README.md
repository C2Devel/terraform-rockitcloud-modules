# K2 Cloud Redis

This module manages one Redis PaaS service through the RockitCloud provider. K2 provisions and manages the nodes, volumes, service security group, and Redis process placement.

## Usage

Set the region and credentials in the calling configuration. The module requires Terraform 1.5.7 or later and c2devel/rockitcloud 26.2.6 or later, under the local provider name aws. Choose an engine version and instance type available in your K2 region. [K2 Redis guide](https://docs.k2.cloud/ru/services/paas/databases/recommendations.html#redis)

~~~hcl
terraform {
  required_providers {
    aws = {
      source = "c2devel/rockitcloud"
    }
  }
}

provider "aws" {
  region = var.region
}

module "redis" {
  source = "./modules/redis"

  name           = "orders-redis"
  service_class  = "database"
  engine_version = "7.2"
  topology       = "sentinel_3"
  instance_type  = var.redis_instance_type
  ssh_key_name   = var.ssh_key_name

  subnet_ids         = var.redis_subnet_ids
  security_group_ids = var.redis_security_group_ids
  data_volume        = { type = "gp2", size = 64 }

  auto_disk_expansion = { condition_value = 80, max_size_gb = 128 }
  persistence_aof     = true
  password            = var.redis_password

  parameters = { maxmemory_policy = "allkeys-lru" }
  monitoring = { monitor_by = var.prometheus_id, monitoring_labels = { app = "orders" } }
  logging    = { log_to = var.elk_id, logging_tags = ["orders"] }
}
~~~

## Examples

Each directory is a Terraform root using the local module. Supply the region, an available instance type, existing network IDs, SSH key name, and a sensitive Redis password. Run `terraform init` and `terraform plan` from the chosen directory.

| Example | Service and placement |
|---|---|
| [Standalone](examples/standalone) | Redis 7.2 cache in one subnet with automatic data volume expansion. The example deletes its K2-created ENI with the service. |
| [Sentinel](examples/sentinel_3) | Redis 7.2 database on three subnets in distinct zones, with an io2 volume and optional Prometheus and ELK integrations. |
| [Three-node native cluster](examples/native_3) | Redis 8.0 cache using three pre-existing ENIs in one zone. |
| [Six-node native cluster](examples/native_6) | Redis 8.0 database using six pre-existing ENIs, two per zone across three zones. Both native examples preserve those ENIs on deletion. |

## Topologies

| topology | VMs | Redis mode |
| --- | ---: | --- |
| standalone | 1 | Single Redis instance |
| sentinel_3 | 3 | Master and two replicas with Sentinel |
| native_3 | 3 | Sharded Redis Cluster |
| native_6 | 6 | Sharded Redis Cluster |

For a single cache, set topology to standalone and supply one subnet or ENI. The default service_class is cacher. Both catalog classes support all four topologies. K2 assigns process roles and replica placement for native clusters. [K2 Redis topologies](https://docs.k2.cloud/ru/services/paas/databases/recommendations.html#redis)

In a six-node Redis 8.0.6 deployment, the cluster had three masters and three replicas. Placing two VMs in each of three zones still left one master and its replica in the same zone. To assess resilience to a zone outage, compare the pairs reported by `CLUSTER NODES` with the zones of their ENIs.

## Network and disks

- Supply either subnet_ids or network_interface_ids and at least one security group. All IDs within each list must be distinct and all selected resources must share a VPC. The lists must have known lengths at plan time. Individual IDs can come from resources created in the same apply.
- A standalone service needs one subnet. HA can use one subnet or three subnets in distinct availability zones. With ENIs, supply one free interface per VM at creation. Place all interfaces in one AZ or distribute them evenly across three AZs. K2 checks availability when it creates the service.
- The caller supplies the network, including the internet gateway, NAT gateway, and default route required by K2. When creating the network in the same configuration, the module call should depend on route creation. With `subnet_ids`, the module defaults to deleting the interfaces K2 creates. With `network_interface_ids`, it defaults to preserving the supplied interfaces. An explicit `delete_interfaces_on_destroy = true` or `false` overrides either default. K2 creates and removes its service security group. [K2 creation wizard](https://docs.k2.cloud/ru/services/paas/databases/index.html#creatingdbservice)
- Set volume sizes as positive integer GiB. Supply positive integer IOPS for io2. Root volume defaults to st2 and 32 GiB. Set data_volume explicitly. The K2 API lists gp2, io2, st2, and st3. Check regional availability of disk types. [K2 CreateService](https://docs.k2.cloud/en/api/paas/actions/CreateService.html)
- Automatic data volume expansion defaults to omitted. When supplied, the threshold must be an integer from 70 to 90 percent. The maximum must be a multiple of 8 GiB, above the actual disk size, and within the K2 quota. The module checks the maximum against the configured size. K2 excludes nv1 from automatic expansion. For a manual increase after automatic growth, set a size larger than the actual size. [Provider disk expansion](https://docs.tf.k2.cloud/resources/paas_service.html#auto_disk_expansion)
- On RockitCloud 26.2.6 a 32 GiB data volume grew to 40 GiB and the next plan was empty with 32 GiB still configured. Before disabling expansion, bring the configured size up to the actual size. Check the `enabled` flag when verifying the change. The provider reported `status = "active"` even after K2 disabled expansion in a separate test.

## Redis settings

| Input | Default | Details |
| --- | --- | --- |
| persistence_rdb | true | Enable RDB snapshots |
| persistence_aof | false | Enable append-only persistence |
| password | null | Optional sensitive string, 8–128 characters |
| parameters.databases | 16 for standalone | Logical database count, 1–2147483647. Set only for standalone |
| parameters.maxmemory_policy | noeviction | Redis memory eviction policy |
| parameters.timeout | 0 | Inactive client timeout, 0–2147483647 seconds |
| parameters.tcp_backlog | 511 | Connection queue length, 1–4096 |
| parameters.tcp_keepalive | 300 | Non-negative integer seconds. Set 0 to disable |
| options | {} | Advanced directives with camelCase keys and string values |
| monitoring | null | Prometheus service ID and optional metric labels |
| logging | null | ELK service ID and optional log tags |

The password cannot contain single quotes, double quotes, backticks, backslashes, or hash signs. Pass it through a sensitive variable, a secret store, or a stable random_password result with a compatible alphabet. Terraform stores the password in state. [K2 Redis parameters](https://docs.k2.cloud/en/api/paas/parameters/redis.html)

Choose Prometheus and ELK services in the same project and VPC. Monitoring label names accept 1–64 ASCII letters, digits, or underscores. Their values can be any ASCII string, including an empty string. [K2 Redis parameters](https://docs.k2.cloud/en/api/paas/parameters/redis.html)

After editing integrations, check the labels on fresh `redis_up` samples and the tags on new log entries. In one Sentinel test, disabling ELK left an old label on all three Prometheus targets while Terraform showed the configured label and an empty plan. Restarting Prometheus restored the expected label in that deployment. The cause is unconfirmed.

Use camelCase names for advanced directives, for example `options = { hz = "20" }`. Redis 7.2.14 accepted updates to `hz` on the running service and restored its original value of 10 when the key was removed. The module passes directive names unchanged. Set append-only persistence through `persistence_aof` and clustering through `topology`. The module rejects their equivalents `appendonly` and `clusterEnabled` in `options`, along with other dedicated settings. [Provider Redis arguments](https://docs.tf.k2.cloud/resources/paas_service.html#redis-argument-reference)

The RockitCloud 26.2.6 schema requires provider extensions for linked load balancers, maintenance windows, service tags, and the explicit maxmemory limit. The reserved inputs load_balancers, maintenance_window, tags, and parameters.maxmemory_mib accept null until those extensions are available in the module. K2 manages its default memory limit. [Provider Redis arguments](https://docs.tf.k2.cloud/resources/paas_service.html#redis-argument-reference) · [K2 Redis parameters](https://docs.k2.cloud/en/api/paas/parameters/redis.html)

## Outputs

| Output | Value |
| --- | --- |
| service_id | K2 service ID |
| name | Service name |
| status | Service status |
| vpc_id | VPC ID reported by K2 |
| endpoints | Named sets of service addresses |
| instances | Instance details from K2, including roles, VM and ENI IDs, IPs, and node endpoints |
| auto_created_security_group_ids | IDs of security groups created by K2 for the service |

Use the named endpoints published by K2. Instance roles can change after a failover. [K2 Redis connectivity](https://docs.k2.cloud/ru/services/paas/databases/recommendations.html#redis)

In the tested Sentinel deployment, K2 published Redis (6379) and HAProxy (5000) endpoints. A Sentinel-aware client could discover the current master by contacting a node's private IP on TCP/26379, authenticating, and issuing `SENTINEL GET-MASTER-ADDR-BY-NAME mymaster`. This also returned the new master after failover. The published endpoints contained no separate Sentinel entry.

## Updating and importing

- Changing name, catalog class, engine version, topology, password, subnets, security groups, root volume, data volume type, or SSH key replaces the service. Plan data migration before applying a replacement to a service with data.
- The provider supports updating the instance type, growing the data volume, changing data volume IOPS, editing automatic expansion, and updating Redis settings and integrations. K2 supports volume growth only. [Provider service lifecycle](https://docs.tf.k2.cloud/resources/paas_service.html)

To adopt an existing service under the example module name, configure its current settings and import the K2 ID.

~~~sh
terraform import module.redis.aws_paas_service.this fm-cluster-XXXXXXXX
~~~

Review the first plan after import, especially the catalog class, topology, and password. A password-protected standalone Redis 7.2 service imported into an empty state on RockitCloud 26.2.6 produced a clean plan with its original configuration.

## Testing

With Terraform 1.7 or later, run the following from the module directory. The test suite uses a mock provider and needs no K2 credentials.

~~~sh
terraform init
terraform validate
terraform test
~~~
