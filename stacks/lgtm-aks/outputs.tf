output "cluster_name" {
  value = module.aks.cluster_name
}

output "node_resource_group" {
  value = module.aks.node_resource_group
}

output "storage_account" {
  value = azurerm_storage_account.lgtm.name
}

output "grafana_admin_password" {
  value     = random_password.grafana_admin.result
  sensitive = true
}

output "grafana_port_forward" {
  description = "How to reach Grafana when grafana_service_type = ClusterIP."
  value       = "az aks get-credentials -g ${var.resource_group_name} -n ${module.aks.cluster_name} && kubectl -n lgtm port-forward svc/grafana 3000:80  # admin / terraform output -raw grafana_admin_password"
}

output "kubelet_identity_object_id" {
  value = module.aks.kubelet_identity_object_id
}

output "azure_monitor_datasource_grant" {
  description = "WARDED (RBAC) — a human runs this so Grafana's Azure Monitor datasource (managed identity auth) can read platform metrics/logs for the resource groups it should see."
  value       = "az role assignment create --assignee-object-id ${module.aks.kubelet_identity_object_id} --assignee-principal-type ServicePrincipal --role 'Monitoring Reader' --scope /subscriptions/${var.subscription_id}/resourceGroups/${var.resource_group_name}   # repeat for rg-sigilworks-site etc."
}

output "resource_group_name" {
  description = "Resource group holding the lab. destroy.sh keys on this."
  value       = data.azurerm_resource_group.this.name
}
