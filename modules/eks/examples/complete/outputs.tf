output "cluster_name" {
  value = module.eks.cluster_name
}

output "cluster_status" {
  value = module.eks.cluster_status
}

output "module_cluster_security_group_id" {
  value = module.eks.module_cluster_security_group_id
}

output "k2_primary_security_group_id" {
  value = module.eks.k2_primary_security_group_id
}

output "cluster_attached_security_group_ids" {
  value = module.eks.cluster_attached_security_group_ids
}

output "managed_node_groups" {
  value = module.eks.eks_managed_node_groups
}

output "cluster_kubeconfig" {
  value     = module.eks.cluster_kubeconfig
  sensitive = true
}
