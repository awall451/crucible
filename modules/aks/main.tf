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

resource "azurerm_kubernetes_cluster" "this" {
  name                = "aks-${local.name}"
  resource_group_name = var.resource_group_name
  location            = var.location
  dns_prefix          = local.name
  kubernetes_version  = var.kubernetes_version
  node_resource_group = "rg-${local.name}-aks-nodes"
  sku_tier            = var.sku_tier

  default_node_pool {
    name            = "system"
    vm_size         = var.vm_size
    vnet_subnet_id  = var.node_subnet_id
    os_disk_size_gb = var.os_disk_size_gb
    os_sku          = "AzureLinux"

    auto_scaling_enabled = var.auto_scaling_enabled
    node_count           = var.auto_scaling_enabled ? null : var.node_count
    min_count            = var.auto_scaling_enabled ? var.min_node_count : null
    max_count            = var.auto_scaling_enabled ? var.max_node_count : null

    upgrade_settings {
      max_surge = "10%"
    }
  }

  identity {
    type = "SystemAssigned"
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_policy      = var.network_policy
    load_balancer_sku   = "standard"
    outbound_type       = "loadBalancer"
    pod_cidr            = var.pod_cidr
    service_cidr        = var.service_cidr
    dns_service_ip      = var.dns_service_ip
  }

  oidc_issuer_enabled       = true
  workload_identity_enabled = true

  tags = local.tags

  lifecycle {
    # AKS patches the node image and patch version out from under Terraform, and
    # the autoscaler moves node_count. Without these, every plan after a
    # platform patch or a scaling event shows a spurious diff.
    ignore_changes = [
      kubernetes_version,
      default_node_pool[0].node_count,
    ]
  }
}
