output "cluster_name" {
  description = "Name of the AKS cluster."
  value       = azurerm_kubernetes_cluster.this.name
}

output "cluster_id" {
  description = "Resource ID of the AKS cluster."
  value       = azurerm_kubernetes_cluster.this.id
}

output "node_resource_group" {
  description = "AKS-managed resource group holding nodes, disks, and the load balancer. Deleted with the cluster."
  value       = azurerm_kubernetes_cluster.this.node_resource_group
}

output "oidc_issuer_url" {
  description = "OIDC issuer URL, for federating workload identities."
  value       = azurerm_kubernetes_cluster.this.oidc_issuer_url
}

output "kubelet_identity_object_id" {
  description = "Object ID of the kubelet identity, for granting pull access to a container registry."
  value       = azurerm_kubernetes_cluster.this.kubelet_identity[0].object_id
}

output "tags" {
  description = "The conventional tag set this module applied."
  value       = local.tags
}

output "kube_config_raw" {
  description = "Admin kubeconfig. Sensitive: this is full cluster-admin. Prefer az aks get-credentials over writing this to disk."
  value       = azurerm_kubernetes_cluster.this.kube_config_raw
  sensitive   = true
}
