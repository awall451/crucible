terraform {
  required_version = ">= 1.9"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.81"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.38"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }

  # Backend settings are supplied at init time from backend.hcl (gitignored).
  backend "azurerm" {
    use_azuread_auth = true
  }
}

provider "azurerm" {
  subscription_id = var.subscription_id
  features {}
}

# Cluster-admin kubeconfig from the AKS module, decoded for the Helm and
# Kubernetes providers. Never written to disk by this stack.
locals {
  kc = yamldecode(module.aks.kube_config_raw)
  kube = {
    host                   = local.kc.clusters[0].cluster.server
    cluster_ca_certificate = base64decode(local.kc.clusters[0].cluster["certificate-authority-data"])
    client_certificate     = base64decode(local.kc.users[0].user["client-certificate-data"])
    client_key             = base64decode(local.kc.users[0].user["client-key-data"])
  }
}

provider "kubernetes" {
  host                   = local.kube.host
  cluster_ca_certificate = local.kube.cluster_ca_certificate
  client_certificate     = local.kube.client_certificate
  client_key             = local.kube.client_key
}

provider "helm" {
  kubernetes = {
    host                   = local.kube.host
    cluster_ca_certificate = local.kube.cluster_ca_certificate
    client_certificate     = local.kube.client_certificate
    client_key             = local.kube.client_key
  }
}
