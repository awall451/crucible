output "vm_id" {
  description = "Resource ID of the virtual machine."
  value       = azurerm_linux_virtual_machine.this.id
}

output "vm_name" {
  description = "Name of the virtual machine."
  value       = azurerm_linux_virtual_machine.this.name
}

output "private_ip" {
  description = "Private IP address on the node subnet."
  value       = azurerm_network_interface.this.private_ip_address
}

output "public_ip" {
  description = "Public IP address, or null when assign_public_ip is false."
  value       = var.assign_public_ip ? azurerm_public_ip.this[0].ip_address : null
}

output "ssh_command" {
  description = "Ready-to-paste SSH command. Null when there is no public IP."
  value       = var.assign_public_ip ? "ssh ${var.admin_username}@${azurerm_public_ip.this[0].ip_address}" : null
}

output "nsg_name" {
  description = "Name of the network security group governing inbound access."
  value       = azurerm_network_security_group.this.name
}

output "principal_id" {
  description = "Object ID of the system-assigned managed identity, for granting the machine access to other Azure resources."
  value       = azurerm_linux_virtual_machine.this.identity[0].principal_id
}

output "tags" {
  description = "The conventional tag set this module applied."
  value       = local.tags
}
