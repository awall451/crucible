output "cluster_name" {
  description = "AKS cluster name, for az aks get-credentials."
  value       = module.aks.cluster_name
}

output "resource_group_name" {
  description = "Resource group holding the lab."
  value       = data.azurerm_resource_group.lab.name
}

output "node_resource_group" {
  description = "AKS-managed group holding nodes, disks, and the load balancer. Deleted with the cluster."
  value       = module.aks.node_resource_group
}

output "oidc_issuer_url" {
  description = "OIDC issuer URL for workload identity federation."
  value       = module.aks.oidc_issuer_url
}

output "teardown_deadline" {
  description = "Destroy this lab on or before this date."
  value       = var.teardown_deadline
}
