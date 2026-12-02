# RockitCloud EKS Terraform module

This module provides an AWS-style interface for the subset of EKS supported by
the [`c2devel/rockitcloud`](https://registry.terraform.io/providers/c2devel/rockitcloud/latest)
provider.

It is an independent implementation, not a fork or wrapper of
`terraform-aws-modules/eks/aws`. Input and output names follow
`terraform-aws-eks` v21 where the RockitCloud API has equivalent behavior.

## Requirements

- Terraform `>= 1.5.7`
- `c2devel/rockitcloud` provider `>= 26.2.4`
- An existing VPC and at least one subnet (exactly one for non-HA control planes)
- Credentials supplied through `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY`,
  or a shared credentials profile

## Supported

- EKS clusters with existing VPC subnets
- HA and non-HA control planes via `legacy_cluster_params.master_config`
- Direct RockitCloud `legacy_cluster_params`
- terraform-aws-eks v20 and v21 input aliases
- IPv4 Kubernetes service networks
- Cluster and shared node security groups
- Multiple `eks_managed_node_groups`
- Node group scaling, instance types, disk size, labels, taints and `update_config`
- K2 certificate-based kubeconfig

## Usage

This root configuration assumes a checkout named `terraform-rockitcloud-modules`
beside your `.tf` files. Set the three input variables to your existing network
and trusted client CIDRs. For a configuration that also creates the network, see
[`examples/complete`](examples/complete).

```hcl
terraform {
  required_version = ">= 1.5.7"

  required_providers {
    aws = {
      source  = "c2devel/rockitcloud"
      version = ">= 26.2.4"
    }
  }
}

provider "aws" {
  region = "ru-msk"
}

variable "vpc_id" {
  type = string
}

variable "subnet_ids" {
  type = list(string)
}

variable "cluster_api_access_cidrs" {
  type = list(string)
}

module "eks" {
  source = "./terraform-rockitcloud-modules/modules/eks"

  name               = "example"
  kubernetes_version = "1.33.1"
  vpc_id             = var.vpc_id
  # HA control plane: pass one subnet per AZ when available.
  subnet_ids = var.subnet_ids

  cluster_api_access_cidrs = var.cluster_api_access_cidrs

  legacy_cluster_params = {
    master_config = {
      high_availability = true
      # K2 requires a master type with at least 2 CPUs and 8 GiB RAM.
      instance_type = "c5.2large"
      volume_type   = "gp2"
      volume_size   = 64
    }
  }

  eks_managed_node_groups = {
    general = {
      instance_types = ["c5.large"]
      min_size       = 1
      max_size       = 3
      desired_size   = 2
    }
  }
}

output "cluster_kubeconfig" {
  value     = module.eks.cluster_kubeconfig
  sensitive = true
}
```

Provide credentials through `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY`, or
through a shared credentials profile. Do not store credentials in Terraform
configuration or example files.

Save the generated kubeconfig:

```shell
umask 077
terraform output -raw cluster_kubeconfig > kubeconfig
KUBECONFIG=./kubeconfig kubectl get nodes
```

The kubeconfig output and Terraform state contain client credentials. The
example uses a private API address; run `kubectl` from a network that can reach
the VPC, or configure `master_config.public_ip` with an existing Elastic IP.

## Network contract

Like `terraform-aws-eks`, this module does not create a VPC or subnets. Supply
`vpc_id` and `subnet_ids` from an existing network or a separate VPC module.

K2 creates a cluster only in a network that meets two requirements:

- the VPC has an internet gateway and a NAT gateway. Without the NAT gateway,
  creation fails with `VPC ... does not have NAT gateway`;
- the default route (`0.0.0.0/0`) of every cluster subnet points to the NAT
  gateway, not to the internet gateway. Otherwise creation fails with
  `Subnet ... has a default route to internet gateway`. K2 cannot create the
  NAT gateway without an internet gateway, so keep the internet gateway
  attached.

K2 checks both only when it creates the cluster; some security groups and rules
may already exist by then. Neither `terraform plan` nor this module can
detect them in advance. If the network is created in the same configuration,
make the module depend on the NAT gateway and the route table associations
(see [`examples/complete`](examples/complete)).

K2 control-plane subnet cardinality depends on HA mode:

- `master_config.high_availability = false` (non-HA) requires **exactly one**
  control-plane subnet. The module fails early if more than one is supplied.
- `high_availability = true`, or omitting `legacy_cluster_params` entirely (cloud defaults),
  allows one or more control-plane subnets. Prefer one subnet per AZ for
  multi-AZ HA; a single subnet remains valid when masters are placed via a
  placement group inside one AZ.

`control_plane_subnet_ids` overrides only the control-plane list; managed node
groups still default to `subnet_ids`.

`cluster_api_access_cidrs` controls access to the Kubernetes API through the
cluster security group. The module creates one ingress rule
per CIDR on the cluster security group for `cluster_api_port` (default `6443`).
It does not configure the unsupported AWS EKS public endpoint attributes.

An unset or empty list is rejected: the module does not open `0.0.0.0/0`
implicitly. Pass the **client source CIDRs**: private client networks for a
private API address, or public client addresses for an Elastic IP endpoint.
Do not pass the cluster Elastic IP itself. Public-client example:
`["203.0.113.10/32", "198.51.100.0/24"]`.

K2 stores one CIDR per security group rule, so the same applies to
`security_group_additional_rules` and `node_security_group_additional_rules`:
an entry with several `cidr_blocks` is expanded into one rule per CIDR. The
first CIDR keeps the entry key (`ssh`), each further CIDR gets
`<key>:<cidr>` (`ssh:198.51.100.7/32`). Appending or removing trailing CIDRs
only adds or removes those rules. Removing the **first** CIDR or reordering
the list moves a CIDR to another key, and the apply can fail with
`InvalidPermission.Duplicate` if the new rule is created before the old one is
deleted; run `terraform apply` again to finish. Entries that use `self` or a
source security group are never expanded, since their `cidr_blocks` are ignored.
An explicit rule key must not equal a generated `<key>:<cidr>` key from another
entry; such collisions are rejected instead of silently dropping a rule.

Because each CIDR identifies its own rule, the CIDRs must be known at plan
time. A value known only after apply, such as the address of an Elastic IP
created in the same configuration, is accepted only as the **single** CIDR of
an additional rule. In `cluster_api_access_cidrs`, or next to other CIDRs
in one additional rule, it fails the plan with `Invalid for_each argument`;
put it in a rule of its own or create the address in an earlier apply.

The module exposes the security-group model without conflating its parts:

- `module_cluster_security_group_id` is the module-created or supplied API SG.
- `k2_primary_security_group_id` is the primary SG reported by K2.
- `cluster_attached_security_group_ids` are the SGs explicitly sent in
  `vpc_config`; `cluster_all_security_group_ids` combines these with the K2
  primary SG.

To reuse existing security groups, use these settings in the module call above
(the other inputs stay the same):

```hcl
create_security_group      = false
security_group_id          = "sg-cluster-existing"
create_node_security_group = false
node_security_group_id     = "sg-nodes-existing"

node_security_group_additional_rules = {
  ssh = {
    type        = "ingress"
    protocol    = "tcp"
    from_port   = 22
    to_port     = 22
    cidr_blocks = ["203.0.113.10/32"]
  }
}
```

Use **different IDs** for the cluster and node security groups: the module
creates connectivity rules in both, so a shared ID would produce duplicates.
`vpc_id` is required whenever either security group is created by the module;
it can be omitted when both groups are supplied.

K2 attaches both groups through cluster `vpc_config.security_group_ids`; node
groups have no separate SG attachment field. Additional rules can still be
applied to the supplied groups.

K2 always creates its own primary cluster security group, whatever is passed
here; it is reported as `k2_primary_security_group_id` and is not managed by
Terraform. Supplying existing groups therefore does not mean that no new group
appears. With the defaults (`create_security_group = true`) the module also
creates `<cluster>-cluster`, so supplying only `node_security_group_id` still
leaves two new groups.

A supplied cluster or node group must not contain network interfaces with
`sourceDestCheck` disabled, such as a NAT instance. The module uses both
groups as the **source** of its connectivity rules (`cluster_from_node`,
`node_from_cluster`, `node_self`), and K2 rejects such rules:

```
Error: InvalidParameterCombination: 'sourceDestCheck' of eni-… is disabled
```

The cluster is still created, but without these rules, so nodes cannot reach
the control plane. `node_security_group_enable_recommended_rules = false` drops
`node_self` and the default egress on a module-created node SG, but keeps the
cross-group rules and does not solve this restriction. Use a group without such interfaces, or
attach the group through `additional_security_group_ids`, where the module
never uses it as a rule source.

K2 attaches every group in `vpc_config` to every cluster node, masters and
workers alike, but attaches them to workers only when the workers are created.
Changing the attached SG set updates the cluster in place and **replaces all
managed node groups** in the same apply, so the workers get the new set; see
[Changes that replace resources](#changes-that-replace-resources).

The module does **not** put the `kubernetes.io/cluster/<cluster>` tag on its
security groups, even when the same key comes in through `tags`. The cluster
and its node groups still get it. The K2 NLB provider
(`aws-load-balancer-controller`) needs exactly one security group with that tag
on every node interface. K2 already tags its primary cluster security group,
and it attaches that group to every node. A second tagged group leaves the
load balancer target groups empty. `Service` events still show
`Successfully reconciled`, and the error appears only on the
`TargetGroupBinding`:

```
expected exactly one securityGroup tagged with kubernetes.io/cluster/<cluster>
for eni eni-…, got: [sg-… sg-… sg-…]
```

The same applies to groups passed in `security_group_id`,
`node_security_group_id`, `additional_security_group_ids`, or tagged through
`security_group_tags` / `node_security_group_tags`: keep the cluster tag off
them. Load balancers are `internal` by default. For an external address, set
`service.beta.kubernetes.io/aws-load-balancer-scheme: internet-facing` on the
`Service`.

The controller registers every worker node as a target, including the VM that
K2 creates for `ingress_config`. Terraform does not manage that VM, so the
module cannot label or exclude it. To keep it out of a load balancer, select
targets by a node group label on the `Service`, for example:

```yaml
metadata:
  annotations:
    service.beta.kubernetes.io/aws-load-balancer-target-node-labels: role=general
```

Unlike a manual label on the ingress VM, this survives node and cluster
replacement.

Security groups use deterministic names by default (`<cluster>-cluster` and
`<cluster>-node`). Set the corresponding `*_use_name_prefix` input to `true`
only when the provider-generated timestamp suffix is desired.

All rules are separate resources. Module-created cluster SGs allow all IPv4
egress; module-created node SGs do so when recommended rules are enabled.
Additional egress rules add permissions; they cannot restrict an existing
allow-all rule. External SGs keep their own outbound policy: the module adds
connectivity and requested additional rules, but no default egress to them.

## Managed node groups

The `eks_managed_node_groups` map intentionally supports only fields accepted
by the current RockitCloud provider. Node groups inherit the cluster Kubernetes
version. Per-group `kubernetes_version` (v21) and `cluster_version` (v20) are
accepted for syntax compatibility but are not sent to the K2 API.

`eks_managed_node_group_defaults` supplies shared values. Non-null per-group
values override them with a **shallow merge**: maps such as `labels`, `tags` and
`taints`, and objects such as `update_config`, replace the corresponding shared
value as a whole. Null attributes behave as omitted values. Set `create = false`
on an individual group to skip it; `create` in shared defaults is not used.

- `name`, `subnet_ids`
- `min_size`, `max_size`, `desired_size` — `min_size` and `desired_size` may be
  `0` to scale a group to zero; `max_size` must be at least `1`. If neither the
  group nor the shared defaults set `desired_size`, it defaults to the greater
  of `min_size` and `1`. With the Cluster
  Autoscaler enabled, `desired_size` applies only at creation (see
  [RockitCloud cluster parameters](#rockitcloud-cluster-parameters))
- `instance_types`, `capacity_type = "ON_DEMAND"`, `disk_size`
- `labels`, `taints`, `update_config`
- `remote_access.ec2_ssh_key` — **name of an existing K2 key pair**, not the
  public-key material
- `tags`

`update_config` accepts exactly one of `max_unavailable` or
`max_unavailable_percentage`. K2 stores these values, but this module does not
implement rolling replacement: changes marked as replacement below recreate
the whole group. Removing `update_config` leaves the last API value in place
because the provider treats the block as computed.

IAM roles, custom AMIs, release versions, custom launch templates and
`remote_access.source_security_group_ids` produce an early validation error
instead of being silently ignored. The K2 API rejects `sourceSecurityGroups`
with `UnsupportedArgument`, and because the attribute forces replacement, an
existing node group would be destroyed before the failed create. The K2-managed launch
template returned by the API is a computed attribute and is not configuration
drift.

The early error covers only these attributes: `node_role_arn`, `ami_id`,
`ami_type`, `release_version`, `force_update_version`,
`create_launch_template`, `launch_template_id`, `launch_template_name` and
`remote_access.source_security_group_ids`. **Any other attribute that is not in
the list above is ignored without an error or a warning**, both in
`eks_managed_node_groups` and in `eks_managed_node_group_defaults`. This
includes other `terraform-aws-modules/eks` node group inputs such as
`iam_role_arn`, `block_device_mappings`, `bootstrap_extra_args` or
`metadata_options`: they have no effect here. For example, the node disk size
is set with `disk_size`, not with `block_device_mappings`.

Taint keys and values are checked against the Kubernetes rules at plan time.
Without this check, RockitCloud provider 26.2.4 can report a successful
update for an invalid value such as `-v` even though the taint on the node
stays unchanged and the next plan proposes the same update. `ingress_config.volume_type` and
`docker_registry_config.volume_type` must be `gp2`, `io2`, `st2` or `st3`.

The module does not open TCP/22 on the node security group. If SSH from a
bastion or CIDR is needed, add a rule through `node_security_group_additional_rules`.

## RockitCloud cluster parameters

Use `legacy_cluster_params` directly. Its nested blocks match the provider
schema: `master_config`, `ingress_config`, `docker_registry_config`,
`ebs_provider_config`, `nlb_provider_config`, `cluster_autoscaler_config`,
`placement_config`, and `user_data_config`.

The provider enables an integrated service whenever its nested block is
present (`*_required` is hardcoded to `true` except for Cluster Autoscaler).
To disable ingress, EBS, NLB, or the docker registry, omit that nested block
or set the matching `*_required = false` so this module does not send it.

`master_config.high_availability` selects the K2 HA control plane (three
masters). `legacy_cluster_params` is optional, but when supplied it must contain
a non-null `master_config`. Omitting the entire block uses cloud defaults.
Live testing produced three masters with 64 GiB gp2 disks and a clean subsequent
plan; these are observed cloud defaults, not values enforced by this module. Set
`high_availability = false` only for a single-master cluster, and pair it with
exactly one control-plane subnet.

`master_config.instance_type` must have at least 2 CPUs and 8 GiB RAM, for
example `c5.2large`. Smaller types such as `c5.large` are rejected when the
cluster is created (`IncompatibleMasterInstanceType`). `terraform plan` does
not catch this. Worker node and ingress types have no such minimum.

`ebs_provider_config.ebs_user` and `nlb_provider_config.nlb_user` take the
K2 **user name** as shown in the console, for example `"eks user"`, including
spaces. The user login and the user ID are rejected with `EbsUserNotFound`. The
user needs `EKSCSIPolicy` (EBS), `EKSNLBPolicy` (NLB), or `EKSClusterPolicy`
(both). K2 returns the user ID in these fields after creation, so the module
ignores later changes to `ebs_user` and `nlb_user`. Otherwise every apply would
replace the cluster. To switch to another user, change the value and run
`terraform apply -replace='module.<name>.aws_eks_cluster.this[0]'`. Adding or
removing the whole block still replaces the cluster as usual. K2 deploys the
EBS CSI driver (`ebs.csi.aws.com`) but no StorageClass, so create one yourself.

`cluster_autoscaler_config.cluster_autoscaler_user` behaves the same way: pass
the K2 user name, K2 returns the user ID, and the module ignores later changes
to the field, so switching to another user also needs `-replace`.

With the Cluster Autoscaler enabled (`cluster_autoscaler_config` present and
`cluster_autoscaler_required` not `false`), the autoscaler owns the size of
every node group, and K2 reports the current size in `desired_size`. The module
then uses `desired_size` only when a node group is created and ignores it
afterwards; otherwise each apply would undo the autoscaler. `min_size` and
`max_size` stay managed by Terraform and are the autoscaler bounds. Keep them
around the current size: K2 may reject bounds that exclude it. Without the
autoscaler, Terraform manages `desired_size` as usual. For this the module
declares the node groups as two resources, `aws_eks_node_group.autoscaled` and
`aws_eks_node_group.this`. Enabling or disabling the autoscaler replaces the
cluster and its node groups, so the groups move between the two on their own.

The docker registry is available only on single-master clusters. K2 rejects
`docker_registry_config` on an HA control plane with
`UnsupportedHighAvailabilityService`. It does so only when it creates the
cluster, and both settings force replacement, so on a running cluster the old
cluster and its node groups would already be destroyed by then. The module
therefore fails at plan time when `docker_registry_config` is sent without
`master_config.high_availability = false`.

Almost every `legacy_cluster_params` field is `ForceNew` in the provider:
changing HA mode, master instance type, master Elastic IP, ingress, or similar
settings **replaces the cluster**. See
[Changes that replace resources](#changes-that-replace-resources) for the
full list.

`placement_config` places the masters on K2 dedicated hosts (`tenancy`,
`affinity` = `default` or `host`, plus `host_id`). A block that only holds the
defaults (`tenancy = "default"`, `affinity` unset or `"default"`, no
`host_id`) is not sent: the provider never reads such a block back, so with
its `ForceNew` fields it would replace the cluster on every apply. Adding a
non-default `placement_config` to an existing cluster replaces it.

**Set `user_data_config` when the cluster is created.** The script is sent as
plain text, not base64. K2 runs it only on nodes that start after the user
data is set. Nodes already running are not affected, so scale a node group or
replace it to roll a change out. Changing or removing existing user data works
in place. Adding user data to a running cluster that was created without it
does not work. `terraform plan` shows a harmless-looking `update in-place`, but
K2 fails the update, drops the script and puts the cluster into the `ERROR`
state. Retrying returns `InternalError` (HTTP 500). The cluster keeps running,
but it stays in `ERROR`, and the only known way out is to replace it, for
example `terraform apply -replace='module.<name>.aws_eks_cluster.this[0]'` with
`user_data_config` set. Plan that replacement up front instead of adding user
data in place.

`cluster_remote_access`, `pod_ipv4_cidr`, and `role_arn` expose the remaining
K2 cluster settings outside `legacy_cluster_params`. `cluster_remote_access`
and node-group `remote_access.ec2_ssh_key` both take the **key pair name**
already registered in the project, for example `my-key`.

## Changes that replace resources

The K2 API can update in place only the cluster security groups, cluster user
data, and node group labels, taints, scaling and update settings. Every other
change destroys the resource and creates it again, together with the workload
running on it. Always check `terraform plan` for `must be replaced` before
applying.

**Cluster replaced** (`aws_eks_cluster.this`):

| Module input | Provider attribute |
|---|---|
| `name` / `cluster_name` | `name` |
| `kubernetes_version` / `cluster_version` | `version` |
| `subnet_ids`, or `control_plane_subnet_ids` when set | `vpc_config.subnet_ids` |
| `service_ipv4_cidr`, `pod_ipv4_cidr`, `ip_family` | `kubernetes_network_config` |
| `role_arn` | `role_arn` |
| `cluster_remote_access` | `remote_access_config` |
| any field of `master_config`, `ingress_config`, `docker_registry_config`, `placement_config`; `cluster_autoscaler_config.cluster_autoscaler_required` | `legacy_cluster_params` |
| `ebs_provider_config.ebs_user`, `nlb_provider_config.nlb_user`, `cluster_autoscaler_config.cluster_autoscaler_user`: ignored after creation, so changing them needs `-replace` (see [RockitCloud cluster parameters](#rockitcloud-cluster-parameters)) | `legacy_cluster_params` |
| adding or removing one of these blocks, including through its `*_required` flag | `legacy_cluster_params` |

**Cluster updated in place:**

| Module input | Effect |
|---|---|
| `additional_security_group_ids`, `create_security_group`, `security_group_id`, `create_node_security_group`, `node_security_group_id` | `vpc_config.security_group_ids` updated; **all node groups are replaced** (see below) |
| `legacy_cluster_params.user_data_config` | user data changed or removed; applies only to nodes started afterwards. **Adding** it to a cluster created without user data puts the cluster into `ERROR` (see [RockitCloud cluster parameters](#rockitcloud-cluster-parameters)) |
| `tags` | tags updated |
| `cluster_api_access_cidrs`, `security_group_additional_rules`, `node_security_group_additional_rules` | only security group rules change; the cluster is untouched |

K2 deletes managed node groups together with their cluster. A cluster
replacement therefore also replaces every node group in the same apply
(`replace_triggered_by` on the cluster ARN), so the new cluster comes up with
its nodes.

K2 also applies a changed cluster security group set only to the masters:
running workers keep the groups they were created with, and a removed group
cannot be deleted while they use it (`DependencyViolation`). The module
therefore replaces every node group whenever
`vpc_config.security_group_ids` changes. Adding a single group to
`additional_security_group_ids` recreates all workers together with their
workload. Other in-place cluster updates leave node groups untouched.

**Node group replaced** (`aws_eks_node_group.this`, or
`aws_eks_node_group.autoscaled` with the Cluster Autoscaler enabled):

| Module input | Provider attribute |
|---|---|
| map key | Terraform resource address (also `node_group_name` when `name` is omitted) |
| `name` | `node_group_name` |
| `subnet_ids` (per group, or the module-level `subnet_ids` it defaults to) | `subnet_ids` |
| `instance_types` | `instance_types` |
| `disk_size` | `disk_size` |
| `capacity_type` | `capacity_type` |
| `remote_access` | `remote_access` |
| any cluster replacement | `replace_triggered_by` (cluster ARN) |
| any change of the cluster security group set (inputs listed under "Cluster updated in place") | `replace_triggered_by` (`vpc_config.security_group_ids`) |

**Node group updated in place:** `min_size`, `max_size`, `desired_size`,
`labels`, `taints`, `update_config`, `tags`. With the Cluster Autoscaler
enabled, `desired_size` is ignored after the group is created.

These updates complete normally with the provider version this module
requires. Provider versions before 26.0.0 ended them with
`PathNotFoundError: Specified path does not exist` although K2 had accepted the
change.

## Compatibility aliases

Current `terraform-aws-eks` v21 names are preferred:

- `name`
- `kubernetes_version`
- `additional_security_group_ids`
- `ip_family`
- `service_ipv4_cidr`
- `create_security_group`
- `security_group_id`
- `security_group_name`, `security_group_use_name_prefix`
- `security_group_description`, `security_group_additional_rules`
- `security_group_tags`
- `timeouts`

For migration from older configurations, the module also accepts:

- `cluster_name`
- `cluster_version`
- `cluster_additional_security_group_ids`
- `cluster_ip_family`
- `cluster_service_ipv4_cidr`
- `create_cluster_security_group`
- `cluster_security_group_id`
- `cluster_security_group_name`, `cluster_security_group_use_name_prefix`
- `cluster_security_group_description`
- `cluster_security_group_additional_rules`, `cluster_security_group_tags`
- `cluster_timeouts`

Equivalent old and new values may be supplied together. Conflicting values
produce an early error.

## Important differences from AWS EKS

- Cluster version changes, and most other cluster and node group settings,
  replace the resource; see
  [Changes that replace resources](#changes-that-replace-resources).
- Authentication uses `data.aws_eks_cluster_kubeconfig`, not IAM tokens.
- `cluster_endpoint` may be empty even when the kubeconfig is valid.
- Only IPv4 and `ON_DEMAND` managed node groups are supported.
- Node group custom launch templates and SSM AMI discovery are not supported.
- Non-HA control planes require exactly one subnet; HA control planes may use
  one or more subnets (multi-AZ when available). Put the master in one subnet
  and workers in others with:
  `subnet_ids = [...]` and `control_plane_subnet_ids = ["subnet-master"]`.
- When `master_config.public_ip` is an Elastic IP, kubeconfig uses that public
  address. Allow **your client public CIDR** in `cluster_api_access_cidrs`,
  not the Elastic IP itself. Access from inside the VPC should use the private
  API address; hairpin NAT to the EIP often times out.
- The in-cluster Kubernetes Dashboard is a ClusterIP service. Expose it with a
  NodePort, LoadBalancer, or Ingress; the module does not publish it.
- IAM/IRSA, EKS access entries, managed addons, KMS, CloudWatch Logs, Fargate,
  self-managed groups, Karpenter and EKS Auto Mode are not implemented.

## Migrating existing default outbound rules

Default outbound rules now use separate `aws_security_group_rule.cluster_egress`
and `aws_security_group_rule.node_egress` resources. Inline egress blocks conflict
with additional outbound rules and have been removed. For an existing deployment,
import the existing allow-all IPv4 rules before applying this change:

**Provider limitation:** live testing with 26.2.4 showed that the rule importer
lowercases SG IDs, causing K2 to reject uppercase IDs with
`InvalidGroupId.Malformed`. The commands below require an importer that preserves
ID case. Do not apply the migration expecting it to adopt existing rules
automatically; a fresh deployment does not require import.

```bash
terraform import 'module.eks.aws_security_group_rule.cluster_egress[0]' 'sg-CLUSTER_egress_-1_0_0_0.0.0.0/0'
terraform import 'module.eks.aws_security_group_rule.node_egress[0]' 'sg-NODE_egress_-1_0_0_0.0.0.0/0'
terraform plan
```

Replace the module address and SG IDs with your deployment's values. Import only
rules that exist: cluster egress is managed only for a module-created cluster SG;
node egress also requires recommended node rules to be enabled. New deployments
create these rules normally. External SGs retain their existing outbound policy.
Do not set `egress = []` during migration: it would remove outbound access.

## Module layout and reference

- [`variables.tf`](variables.tf): complete input types, defaults and validations.
- [`locals.tf`](locals.tf): aliases, normalized node groups and expanded SG rules.
- [`main.tf`](main.tf): cluster, integrated services and kubeconfig data source.
- [`node_groups.tf`](node_groups.tf): ordinary and autoscaled managed node groups.
- [`security_groups.tf`](security_groups.tf): security groups and standalone rules.
- [`outputs.tf`](outputs.tf): all outputs, including sensitive `cluster_kubeconfig`.
- [`versions.tf`](versions.tf): Terraform and provider constraints.

The two node group resources are intentional: Terraform cannot make
`lifecycle.ignore_changes` conditional. Keep their arguments aligned; defaults
and validations are shared in `locals.tf`. Resource addresses are part of the
state contract and should not be renamed without a migration.

## Testing

Using the module requires Terraform `>= 1.5.7`. Running its mock tests requires
[Terraform `>= 1.7.0`](https://developer.hashicorp.com/terraform/language/tests/mocking).
Validation for this revision uses Terraform 1.12.1 and provider 26.2.4; the
provider constraint permits later 26.x releases but is not a claim that each
has been tested.

From this module directory:

```shell
terraform init -backend=false
terraform fmt -check -recursive
terraform validate
terraform test
```

All three test files use a mock provider; no cloud credentials or real resources
are needed. They contain both `plan` and `apply` runs. The latter check outputs
and lifecycle behavior across runs. Mocks cannot confirm K2 API behavior or
network connectivity; live checks are separate. If your provider mirror does
not offer the required version, use a separate `TF_CLI_CONFIG_FILE` configured
for direct provider installation.

## Examples

- [Complete K2 deployment](examples/complete): creates a VPC, NAT and cluster.
- [Direct legacy cluster parameters](examples/legacy-cluster-params): existing
  network, non-HA master and integrated services.
- [Migration from terraform-aws-eks](examples/migration-from-aws-eks): adaptation
  of configuration syntax; it does not migrate AWS resources or their state.

These examples use real providers and create billable resources if applied.
Supply your own network IDs, trusted client CIDRs and service user names.
