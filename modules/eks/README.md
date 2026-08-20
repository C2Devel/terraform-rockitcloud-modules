# RockitCloud EKS Terraform module

This module provides an AWS-style interface for the subset of EKS supported by
the [`c2devel/rockitcloud`](https://registry.terraform.io/providers/c2devel/rockitcloud/latest)
provider.

It is an independent implementation, not a fork or wrapper of
`terraform-aws-modules/eks/aws`. Input and output names follow
`terraform-aws-eks` v21 where the RockitCloud API has equivalent behavior.

## Requirements

- Terraform `>= 1.5.7`
- `c2devel/rockitcloud` provider `~> 25.5.5`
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
- Node group scaling, instance types, disk size, labels, taints and rolling-update settings
- K2 certificate-based kubeconfig

See [COMPATIBILITY.md](COMPATIBILITY.md) for the complete compatibility matrix.

## Usage

```hcl
terraform {
  required_providers {
    aws = {
      source  = "c2devel/rockitcloud"
      version = "~> 25.5.5"
    }
  }
}

provider "aws" {
  region = "ru-msk"
}

module "eks" {
  source = "../terraform-rockitcloud-eks"

  name               = "example"
  kubernetes_version = "1.33.1"
  vpc_id             = aws_vpc.example.id
  # HA control plane: pass one subnet per AZ when available.
  subnet_ids = aws_subnet.example[*].id

  endpoint_public_access_cidrs = ["203.0.113.10/32"]

  legacy_cluster_params = {
    master_config = {
      high_availability = true
      instance_type     = "c5.large"
      volume_type       = "gp2"
      volume_size       = 64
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
```

Provide credentials through `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY`, or
through a shared credentials profile. Do not store credentials in Terraform
configuration or example files.

Save the generated kubeconfig:

```shell
terraform output -raw cluster_kubeconfig > kubeconfig
KUBECONFIG=./kubeconfig kubectl get nodes
```

The kubeconfig output is sensitive and contains client credentials.

## Network contract

Like `terraform-aws-eks`, this module does not create a VPC or subnets. Supply
`vpc_id` and `subnet_ids` from an existing network or a separate VPC module.

K2 control-plane subnet cardinality depends on HA mode:

- `master_config.high_availability = false` (non-HA) requires **exactly one**
  control-plane subnet. The module fails early if more than one is supplied.
- `high_availability = true`, or omitting `master_config` (provider default HA),
  allows one or more control-plane subnets. Prefer one subnet per AZ for
  multi-AZ HA; a single subnet remains valid when masters are placed via a
  placement group inside one AZ.

`control_plane_subnet_ids` overrides only the control-plane list; managed node
groups still default to `subnet_ids`.

`endpoint_public_access_cidrs` is adapted for K2: it creates one ingress rule
per CIDR on the cluster security group for `cluster_api_port` (default `6443`).
It does not configure the unsupported AWS EKS public endpoint attributes.

An unset or empty list is rejected: the module does not open `0.0.0.0/0`
implicitly. Pass the **client** public CIDRs that should call the API, not the
cluster Elastic IP. Example: `["203.0.113.10/32", "198.51.100.0/24"]`.

The module exposes the security-group model without conflating its parts:

- `module_cluster_security_group_id` is the module-created or supplied API SG.
- `k2_primary_security_group_id` is the primary SG reported by K2.
- `cluster_attached_security_group_ids` are the SGs explicitly sent in
  `vpc_config`; `cluster_all_security_group_ids` combines these with the K2
  primary SG.

To reuse existing security groups instead of creating new ones:

```hcl
module "eks" {
  source = "../terraform-rockitcloud-eks"

  create_security_group      = false
  security_group_id          = "sg-cluster-existing"
  create_node_security_group = false
  node_security_group_id     = "sg-nodes-existing" # may be the same ID

  node_security_group_additional_rules = {
    ssh = {
      type        = "ingress"
      protocol    = "tcp"
      from_port   = 22
      to_port     = 22
      cidr_blocks = ["203.0.113.10/32"]
    }
  }
}
```

K2 attaches both groups through cluster `vpc_config.security_group_ids`; node
groups have no separate SG attachment field. Additional rules can still be
applied to the supplied groups.

Changing the explicitly attached SG set is an in-place cluster update.

Security groups use deterministic names by default (`<cluster>-cluster` and
`<cluster>-node`). Set the corresponding `*_use_name_prefix` input to `true`
only when the provider-generated timestamp suffix is desired.

## Managed node groups

The `eks_managed_node_groups` map intentionally supports only fields accepted
by the current RockitCloud provider. Node groups inherit the cluster Kubernetes
version. Per-group `kubernetes_version` (v21) and `cluster_version` (v20) are
accepted for syntax compatibility but are not sent to the K2 API.

- `name`, `subnet_ids`
- `min_size`, `max_size`, `desired_size`
- `instance_types`, `capacity_type = "ON_DEMAND"`, `disk_size`
- `labels`, `taints`, `update_config`
- `remote_access.ec2_ssh_key` — **name of an existing K2 key pair**, not the
  public-key material
- `remote_access.source_security_group_ids` — passed through to the provider
- `tags`

IAM roles, custom AMIs, release versions and custom launch templates produce an
early validation error instead of being silently ignored. The K2-managed launch
template returned by the API is a computed attribute and is not configuration
drift.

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
masters). When `master_config` is omitted, the provider default is HA. Set
`high_availability = false` only for a single-master cluster, and pair it with
exactly one control-plane subnet.

Most `legacy_cluster_params` fields are `ForceNew` in the provider. Changing
HA mode, master instance type, master Elastic IP, ingress, or similar settings
**replaces the cluster**. Scaling a node group (`desired_size`) is an in-place
update.

`cluster_remote_access`, `pod_ipv4_cidr`, and `role_arn` expose the remaining
K2 cluster settings outside `legacy_cluster_params`. `cluster_remote_access`
and node-group `remote_access.ec2_ssh_key` both take the **key pair name**
already registered in the project, for example `my-key`.

## Compatibility aliases

Current `terraform-aws-eks` v21 names are preferred:

- `name`
- `kubernetes_version`
- `additional_security_group_ids`
- `endpoint_public_access_cidrs`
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
- `cluster_endpoint_public_access_cidrs`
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

- Cluster version changes replace the cluster in the current provider.
- Changing HA mode, master size, master Elastic IP, or integrated-service
  blocks also replaces the cluster (`ForceNew`).
- Authentication uses `data.aws_eks_cluster_kubeconfig`, not IAM tokens.
- `cluster_endpoint` may be empty even when the kubeconfig is valid.
- Only IPv4 and `ON_DEMAND` managed node groups are supported.
- Node group custom launch templates and SSM AMI discovery are not supported.
- Non-HA control planes require exactly one subnet; HA control planes may use
  one or more subnets (multi-AZ when available). Put the master in one subnet
  and workers in others with:
  `subnet_ids = [...]` and `control_plane_subnet_ids = ["subnet-master"]`.
- When `master_config.public_ip` is an Elastic IP, kubeconfig uses that public
  address. Allow **your client public CIDR** in `endpoint_public_access_cidrs`,
  not the Elastic IP itself. Access from inside the VPC should use the private
  API address; hairpin NAT to the EIP often times out.
- The in-cluster Kubernetes Dashboard is a ClusterIP service. Expose it with a
  NodePort, LoadBalancer, or Ingress; the module does not publish it.
- IAM/IRSA, EKS access entries, managed addons, KMS, CloudWatch Logs, Fargate,
  self-managed groups, Karpenter and EKS Auto Mode are not implemented.

## Examples

- [Complete K2 deployment](examples/complete)
- [Direct legacy cluster parameters](examples/legacy-cluster-params)
- [Migration from terraform-aws-eks](examples/migration-from-aws-eks)
