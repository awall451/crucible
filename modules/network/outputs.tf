output "vnet_id" {
  description = "Resource ID of the virtual network."
  value       = azurerm_virtual_network.this.id
}

output "vnet_name" {
  description = "Name of the virtual network."
  value       = azurerm_virtual_network.this.name
}

output "node_subnet_id" {
  description = "Resource ID of the node subnet. Pass to the aks module."
  value       = azurerm_subnet.nodes.id
}

output "tags" {
  description = "The conventional tag set this module applied. Reuse it so every resource in a stack is tagged identically."
  value       = local.tags
}
