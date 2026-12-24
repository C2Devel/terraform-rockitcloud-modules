# RockitCloud Terraform Modules

Terraform modules for RockitCloud (K2), using the `c2devel/rockitcloud` provider.

## Modules

| Module | Description |
| --- | --- |
| [`eks`](modules/eks) | Kubernetes cluster, managed node groups and security groups |
| [`elasticsearch`](modules/elasticsearch) | Managed Elasticsearch with standalone, arbitrator and cluster topologies and optional Kibana |
| [`mongodb`](modules/mongodb) | Managed MongoDB databases, users and roles, with [standalone, arbitrator and replica set examples](modules/mongodb#examples) |
| [`mysql`](modules/mysql) | Managed MySQL, MariaDB and Percona services, accounts and databases |
| [`pgsql`](modules/pgsql) | Managed PostgreSQL service, users and databases |
| [`rabbitmq`](modules/rabbitmq) | Managed RabbitMQ with single-node and HA deployments, automatic disk expansion, Prometheus monitoring and ELK logging |
| [`redis`](modules/redis) | Managed Redis cache or database with [standalone, Sentinel and native cluster examples](modules/redis#examples) |

## Usage

Use the chosen subdirectory as the module source. For MySQL, use
`//modules/mysql` with a Git source pinned to a commit. The
[MySQL module guide](modules/mysql) lists tested engines, topologies and lifecycle limits.

For EKS, use `modules/eks`. See its
[usage example](modules/eks#usage), [requirements](modules/eks#requirements)
and [deployment examples](modules/eks#examples).

For Git-based sources, include `//modules/eks` after the repository URL and pin
`ref` to the intended commit. A branch name tracks a moving revision.

