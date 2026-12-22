# RockitCloud Terraform Modules

Terraform modules for RockitCloud (K2), using the `c2devel/rockitcloud` provider.

## Modules

| Module | Description |
| --- | --- |
| [`eks`](modules/eks) | Kubernetes cluster, managed node groups and security groups |
| [`elasticsearch`](modules/elasticsearch) | Managed Elasticsearch with standalone, arbitrator and cluster topologies and optional Kibana |
| [`elk`](modules/elk) | Managed Elasticsearch, Logstash and Kibana as a single logging service, with [standalone, arbitrator and cluster examples](modules/elk/examples) |
| [`kafka`](modules/kafka) | Managed Apache Kafka with [examples for a single broker, combined broker/coordinator nodes and dedicated coordinators](modules/kafka/examples) |
| [`mongodb`](modules/mongodb) | Managed MongoDB databases, users and roles, with [standalone, arbitrator and replica set examples](modules/mongodb#examples) |
| [`mysql`](modules/mysql) | Managed MySQL, MariaDB and Percona services, accounts and databases |
| [`pgsql`](modules/pgsql) | Managed PostgreSQL service, users and databases |
| [`prometheus`](modules/prometheus) | Managed Prometheus, Alertmanager and Grafana on a single VM, with examples for [a subnet](modules/prometheus/examples/subnet) and [an existing ENI](modules/prometheus/examples/eni) |
| [`redis`](modules/redis) | Managed Redis cache or database with [standalone, Sentinel and native cluster examples](modules/redis#examples) |

## Usage

Use the chosen subdirectory as the module source. For MySQL, use
`//modules/mysql` with a Git source pinned to a commit. The
[MySQL module guide](modules/mysql) lists tested engines, topologies and lifecycle limits.

For ELK, use `//modules/elk` with a Git source. See the
[usage example](modules/elk#usage), [access settings](modules/elk#access-to-kibana-and-elasticsearch)
and [update and import limitations](modules/elk#changes-and-import).

For Prometheus, use `//modules/prometheus` with a Git source. See the
[usage example](modules/prometheus#usage), [network and access requirements](modules/prometheus#network-and-access),
[monitoring integrations](modules/prometheus#outputs-and-integrations) and
[update and import limitations](modules/prometheus#changes-and-import).

For EKS, use `modules/eks`. See its
[usage example](modules/eks#usage), [requirements](modules/eks#requirements)
and [deployment examples](modules/eks#examples).

For Git-based sources, include `//modules/eks` after the repository URL and pin
`ref` to the intended commit. A branch name tracks a moving revision.

