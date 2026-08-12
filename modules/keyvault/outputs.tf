output "vault_id" {
  description = "Resource ID of the key vault."
  value       = azurerm_key_vault.this.id
}

output "vault_name" {
  description = "Name of the key vault."
  value       = azurerm_key_vault.this.name
}

output "vault_uri" {
  description = "Vault URI, used by SDKs and the CSI driver."
  value       = azurerm_key_vault.this.vault_uri
}

output "workload_identity_client_id" {
  description = "Client ID of the workload identity. Goes on the Kubernetes service account as azure.workload.identity/client-id."
  value       = var.create_workload_identity ? azurerm_user_assigned_identity.workload[0].client_id : null
}

output "workload_identity_principal_id" {
  description = "Principal (object) ID of the workload identity. This is what a role assignment grants access to -- a privileged operation performed by a human."
  value       = var.create_workload_identity ? azurerm_user_assigned_identity.workload[0].principal_id : null
}

output "workload_identity_name" {
  description = "Name of the user-assigned managed identity."
  value       = var.create_workload_identity ? azurerm_user_assigned_identity.workload[0].name : null
}

output "grant_secrets_user_command" {
  description = "Ready-to-run command granting the workload identity read access to secrets. RBAC writes are a privileged operation, so this is produced rather than performed."
  value = var.create_workload_identity ? join(" ", [
    "az role assignment create",
    "--assignee-object-id ${azurerm_user_assigned_identity.workload[0].principal_id}",
    "--assignee-principal-type ServicePrincipal",
    "--role 'Key Vault Secrets User'",
    "--scope ${azurerm_key_vault.this.id}",
  ]) : null
}
