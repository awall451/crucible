locals {
  name = "${var.client}-${var.workload}"

  tags = merge(
    {
      "managed-by" = var.managed_by
      "client"     = var.client
      "workload"   = var.workload
    },
    var.extra_tags,
  )
}

resource "azurerm_virtual_network" "this" {
  name                = "vnet-${local.name}"
  resource_group_name = var.resource_group_name
  location            = var.location
  address_space       = [var.vnet_cidr]
  tags                = local.tags
}

resource "azurerm_subnet" "nodes" {
  name                 = "snet-${local.name}-nodes"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [var.node_subnet_cidr]
}
