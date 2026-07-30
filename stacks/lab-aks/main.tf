# Ephemeral AKS lab: cluster, overlay network, ArgoCD landing zone.
#
# This is a disposable lab, not a reference architecture. It runs a Free-tier
# control plane with no SLA, a fixed two-node pool, and no ingress. Those are
# the right choices for something built to be destroyed within weeks and the
# wrong ones for anything a client depends on. See examples/minimal for a
# neutral starting point.
#
# The stack does not create the resource group. Resource group creation is a
# privileged operation performed by a human via scripts/bootstrap.sh; a warded
# agent identity is scoped inside the group and cannot create it.

locals {
  extra_tags = {
    "lifecycle"         = "ephemeral"
    "teardown-deadline" = var.teardown_deadline
  }
}

data "azurerm_resource_group" "lab" {
  name = var.resource_group_name
}

module "network" {
  source = "../../modules/network"

  client              = var.client
  workload            = var.workload
  resource_group_name = data.azurerm_resource_group.lab.name
  location            = var.location
  extra_tags          = local.extra_tags
}

module "aks" {
  source = "../../modules/aks"

  client              = var.client
  workload            = var.workload
  resource_group_name = data.azurerm_resource_group.lab.name
  location            = var.location
  node_subnet_id      = module.network.node_subnet_id
  node_count          = var.node_count
  vm_size             = var.vm_size
  extra_tags          = local.extra_tags
}
