# Smallest working crucible configuration: a network and an AKS cluster in an
# existing resource group.
#
# Modules are pinned by tag. Pin deliberately — tracking a moving branch means
# an upstream change can alter infrastructure you did not touch.
#
# This example does not create the resource group. Creating resource groups,
# assigning policy, and setting budgets are privileged operations; see the
# repository README for the human-run bootstrap steps.

terraform {
  required_version = ">= 1.9"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.81"
    }
  }
}

provider "azurerm" {
  subscription_id = var.subscription_id

  features {}
}

module "network" {
  source = "git::https://github.com/awall451/crucible.git//modules/network?ref=v0.1.0"

  client              = var.client
  workload            = var.workload
  resource_group_name = var.resource_group_name
  location            = var.location
}

module "aks" {
  source = "git::https://github.com/awall451/crucible.git//modules/aks?ref=v0.1.0"

  client              = var.client
  workload            = var.workload
  resource_group_name = var.resource_group_name
  location            = var.location
  node_subnet_id      = module.network.node_subnet_id

  # Production clusters should set sku_tier = "Standard" for the uptime SLA and
  # enable autoscaling with an explicit max_node_count, which is the ceiling on
  # the hourly compute bill.
}
