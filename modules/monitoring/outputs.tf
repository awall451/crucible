output "workspace_id" {
  description = "Resource ID of the Log Analytics workspace. Pass to AKS for container insights, or to a VM's diagnostic settings."
  value       = azurerm_log_analytics_workspace.this.id
}

output "workspace_name" {
  description = "Name of the Log Analytics workspace."
  value       = azurerm_log_analytics_workspace.this.name
}

output "workspace_customer_id" {
  description = "Workspace ID (GUID) used by agents to report in."
  value       = azurerm_log_analytics_workspace.this.workspace_id
}

output "action_group_id" {
  description = "Resource ID of the action group, for attaching further alerts."
  value       = azurerm_monitor_action_group.this.id
}

output "alert_names" {
  description = "Names of the metric alerts created."
  value       = [for a in azurerm_monitor_metric_alert.this : a.name]
}

output "daily_quota_gb" {
  description = "The ingestion cap in force. Ingestion stops for the day when reached."
  value       = var.daily_quota_gb
}
