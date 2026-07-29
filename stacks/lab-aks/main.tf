# Ephemeral AKS lab: cluster, overlay network, ArgoCD landing zone.
#
# This stack does NOT create the resource group. Resource group creation is a
# warded operation performed by a human via scripts/bootstrap.sh; the agent
# identity is scoped inside the group and cannot create it.

locals {
  tags = {
    "managed-by"        = "wards-agent"
    "client"            = "sigilworks"
    "workload"          = "lab-aks"
    "lifecycle"         = "ephemeral"
    "teardown-deadline" = var.teardown_deadline
  }
}

data "azurerm_resource_group" "lab" {
  name = var.resource_group_name
}

module "network" {
  source = "../../modules/network"

  name                = var.name
  resource_group_name = data.azurerm_resource_group.lab.name
  location            = var.location
  tags                = local.tags
}

module "aks" {
  source = "../../modules/aks"

  name                = var.name
  resource_group_name = data.azurerm_resource_group.lab.name
  location            = var.location
  node_subnet_id      = module.network.node_subnet_id
  node_count          = var.node_count
  vm_size             = var.vm_size
  tags                = local.tags
}
