resource "azurerm_kubernetes_cluster" "this" {
  name                = "aks-${var.name}"
  resource_group_name = var.resource_group_name
  location            = var.location
  dns_prefix          = replace(var.name, "_", "-")
  kubernetes_version  = var.kubernetes_version
  node_resource_group = "rg-${var.name}-aks-nodes"

  # Free tier: no control-plane charge, no uptime SLA. Correct for a lab.
  sku_tier = "Free"

  default_node_pool {
    name            = "system"
    vm_size         = var.vm_size
    node_count      = var.node_count
    vnet_subnet_id  = var.node_subnet_id
    os_disk_size_gb = var.os_disk_size_gb
    os_sku          = "AzureLinux"

    # Autoscaling off on purpose: a fixed node count is a fixed hourly rate.
    auto_scaling_enabled = false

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
    network_policy      = "calico"
    load_balancer_sku   = "standard"
    outbound_type       = "loadBalancer"
    pod_cidr            = var.pod_cidr
    service_cidr        = var.service_cidr
    dns_service_ip      = var.dns_service_ip
  }

  oidc_issuer_enabled       = true
  workload_identity_enabled = true

  tags = var.tags

  lifecycle {
    # AKS patches the node image and patch version out from under Terraform.
    # Without this, every plan after a platform patch shows a spurious diff.
    ignore_changes = [
      kubernetes_version,
      default_node_pool[0].node_count,
    ]
  }
}
