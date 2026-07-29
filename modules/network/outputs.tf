output "vnet_id" {
  description = "Resource ID of the virtual network."
  value       = azurerm_virtual_network.this.id
}

output "node_subnet_id" {
  description = "Resource ID of the AKS node subnet."
  value       = azurerm_subnet.nodes.id
}
