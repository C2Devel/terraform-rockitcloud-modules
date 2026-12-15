# Kafka deployment examples

| Example | Default deployment | Network inputs |
|---|---|---|
| [Standalone](standalone/) | One broker that also acts as a coordinator | One existing `subnet_id` |
| [Combined HA](combined/) | Three broker/coordinator nodes. Set `broker_count` to choose 3–9 nodes. | `subnet_ids` with one subnet or three subnets in distinct zones |
| [Dedicated coordinators](dedicated/) | Three brokers and three dedicated coordinators with subnet placement. Set `broker_count` to choose 3–9 brokers. | `subnet_ids` or `network_interface_ids`. With ENIs and no explicit `broker_count`, the module infers the broker count from the number of interfaces minus three. |

Use an existing K2 network with an internet gateway, a NAT gateway, and subnet default routes through NAT. The security groups must belong to the service VPC and allow Kafka client traffic on TCP/9092. Choose instance types available in all selected zones. See the [module network requirements](../README.md#topology-and-placement).

In the selected example directory, create `terraform.tfvars` with values from your environment. The examples share these inputs:

```hcl
region             = "ru-msk"
instance_type      = "c5.2large"
security_group_ids = ["sg-REPLACE"]
```

Add the network inputs for the selected example:

- **Standalone** — `subnet_id = "subnet-REPLACE"`.
- **Combined HA** — `subnet_ids = ["subnet-REPLACE-A", "subnet-REPLACE-B", "subnet-REPLACE-C"]`. Supply subnets in three distinct zones, or use one subnet.
- **Dedicated coordinators** — set `coordinator_instance_type = "c5.2large"` and supply `subnet_ids` as for combined HA. To use existing ENIs, supply `network_interface_ids` instead, one per VM. Eight available ENIs placed in one zone or across three zones with a 3/3/2 distribution give five brokers and three coordinators when `broker_count` is omitted.

Set `ssh_key_name` if you want to use an existing SSH key. Supply RockitCloud credentials through the environment or a shared profile.

```bash
terraform init
terraform plan
terraform apply
terraform output bootstrap_servers
```

The examples use Kafka 3.7.0 and `gp2` data volumes. Confirm the service's TLS mode in K2 before configuring a client.
