terraform {
  required_version = ">= 1.9"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.81"
    }
  }

  # Backend settings are supplied at init time from backend.hcl so the
  # generated storage account name stays out of version control.
  # See scripts/bootstrap.sh.
  backend "azurerm" {}
}

provider "azurerm" {
  subscription_id = var.subscription_id

  features {}
}
