output "cluster_arn" {
  description = "RockitCloud EKS cluster identifier exposed through the ARN-compatible attribute."
  value       = try(aws_eks_cluster.this[0].arn, null)
}

output "cluster_certificate_authority_data" {
  description = "Base64-encoded cluster certificate authority data."
  value       = try(aws_eks_cluster.this[0].certificate_authority[0].data, null)
  sensitive   = true
}

output "cluster_endpoint" {
  description = "Kubernetes API endpoint when returned by the provider. K2 may return an empty value; use cluster_kubeconfig."
  value       = try(aws_eks_cluster.this[0].endpoint, null)
}

output "cluster_id" {
  description = "EKS cluster ID."
  value       = try(aws_eks_cluster.this[0].id, null)
}

output "cluster_name" {
  description = "EKS cluster name."
  value       = try(aws_eks_cluster.this[0].name, null)
}

output "cluster_version" {
  description = "Kubernetes version."
  value       = try(aws_eks_cluster.this[0].version, null)
}

output "cluster_platform_version" {
  description = "RockitCloud EKS platform version."
  value       = try(aws_eks_cluster.this[0].platform_version, null)
}

output "cluster_status" {
  description = "RockitCloud EKS cluster status."
  value       = try(aws_eks_cluster.this[0].status, null)
}

output "cluster_primary_security_group_id" {
  description = "Deprecated-compatible name for the K2 primary security group returned by the EKS service."
  value       = try(aws_eks_cluster.this[0].vpc_config[0].cluster_security_group_id, null)
}

output "k2_primary_security_group_id" {
  description = "Primary security group created and returned by the K2 EKS service."
  value       = try(aws_eks_cluster.this[0].vpc_config[0].cluster_security_group_id, null)
}

output "module_cluster_security_group_id" {
  description = "Cluster security group created or supplied through this module."
  value       = local.cluster_security_group_id != "" ? local.cluster_security_group_id : null
}

output "cluster_attached_security_group_ids" {
  description = "Security group IDs explicitly attached through cluster vpc_config."
  value       = try(tolist(aws_eks_cluster.this[0].vpc_config[0].security_group_ids), [])
}

output "cluster_all_security_group_ids" {
  description = "All known cluster security group IDs: the K2 primary group and explicitly attached groups."
  value = distinct(compact(concat(
    try(tolist(aws_eks_cluster.this[0].vpc_config[0].security_group_ids), []),
    [try(aws_eks_cluster.this[0].vpc_config[0].cluster_security_group_id, null)]
  )))
}

output "cluster_service_cidr" {
  description = "Kubernetes service IPv4 CIDR."
  value       = try(aws_eks_cluster.this[0].kubernetes_network_config[0].service_ipv4_cidr, null)
}

output "cluster_ip_family" {
  description = "Kubernetes service IP family."
  value       = try(aws_eks_cluster.this[0].kubernetes_network_config[0].ip_family, null)
}

output "cluster_security_group_arn" {
  description = "ARN-compatible identifier of the created cluster security group."
  value       = try(aws_security_group.cluster[0].arn, null)
}

output "cluster_security_group_id" {
  description = "Deprecated-compatible name for the module-created or supplied cluster security group."
  value       = local.cluster_security_group_id != "" ? local.cluster_security_group_id : null
}

output "node_security_group_arn" {
  description = "ARN-compatible identifier of the created node security group."
  value       = try(aws_security_group.node[0].arn, null)
}

output "node_security_group_id" {
  description = "ID of the created or supplied shared node security group."
  value       = local.node_security_group_id != "" ? local.node_security_group_id : null
}

output "eks_managed_node_groups" {
  description = "Map of RockitCloud EKS managed node group resources."
  value       = merge(aws_eks_node_group.this, aws_eks_node_group.autoscaled)
}

output "eks_managed_node_groups_autoscaling_group_names" {
  description = "Autoscaling group names reported by managed node groups."
  value = compact(flatten([
    for group in merge(aws_eks_node_group.this, aws_eks_node_group.autoscaled) :
    try(group.resources[*].autoscaling_groups[*].name, [])
  ]))
}

output "cluster_kubeconfig" {
  description = "K2-specific certificate-based kubeconfig."
  value       = try(data.aws_eks_cluster_kubeconfig.this[0].kubeconfig, null)
  sensitive   = true
}
