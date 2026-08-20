# LGTM observability stack on an ephemeral AKS cluster.
#
# Loki (logs) + Grafana + Tempo (traces) + Mimir (metrics), each in its
# smallest honest form (single binary / monolithic, Azure Blob backends), plus
# Alloy collectors (grafana/k8s-monitoring) for cluster metrics, events, pod
# logs and OTLP traces, and blackbox synthetic probes for the static sites.
#
# The Helm values are the portable part: the same values run on any cluster
# (eregion k3s via ArgoCD, see gitops/). AKS is the rehearsal venue.
#
# The stack does not create the resource group — a human does, via wards.

locals {
  extra_tags = {
    "lifecycle"         = "ephemeral"
    "teardown-deadline" = var.teardown_deadline
  }
  ns_lgtm = "lgtm"
  ns_mon  = "monitoring"
  cloud   = var.grafana_cloud != null
}

data "azurerm_resource_group" "this" {
  name = var.resource_group_name
}

module "network" {
  source = "../../modules/network"

  client              = var.client
  workload            = var.workload
  resource_group_name = data.azurerm_resource_group.this.name
  location            = var.location
  extra_tags          = local.extra_tags
}

module "aks" {
  source = "../../modules/aks"

  client              = var.client
  workload            = var.workload
  resource_group_name = data.azurerm_resource_group.this.name
  location            = var.location
  node_subnet_id      = module.network.node_subnet_id
  node_count          = var.node_count
  vm_size             = var.vm_size
  extra_tags          = local.extra_tags
}

# ---------------------------------------------------------------- object store
# One storage account, one container per LGTM backend. Standard_LRS, no public
# access. Account-key auth is used by the Helm charts — acceptable for a lab;
# swap for workload identity before anyone depends on it.
resource "random_string" "sa" {
  length  = 5
  upper   = false
  special = false
}

resource "azurerm_storage_account" "lgtm" {
  name                            = substr("st${replace(var.client, "-", "")}${var.workload}${random_string.sa.result}", 0, 24)
  resource_group_name             = data.azurerm_resource_group.this.name
  location                        = var.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  public_network_access_enabled   = true # AKS egress has no private endpoint in this lab
  allow_nested_items_to_be_public = false
  tags = merge({
    "managed-by" = var.managed_by
    "client"     = var.client
    "workload"   = var.workload
  }, local.extra_tags)
}

resource "azurerm_storage_container" "c" {
  for_each              = toset(["loki-chunks", "loki-ruler", "tempo", "mimir-blocks", "mimir-ruler", "mimir-alertmanager"])
  name                  = each.key
  storage_account_id    = azurerm_storage_account.lgtm.id
  container_access_type = "private"
}

# ------------------------------------------------------------------ namespaces
resource "kubernetes_namespace" "lgtm" {
  metadata { name = local.ns_lgtm }
  depends_on = [module.aks]
}

resource "kubernetes_namespace" "monitoring" {
  metadata { name = local.ns_mon }
  depends_on = [module.aks]
}

# ------------------------------------------------------------------------ Loki
resource "helm_release" "loki" {
  name       = "loki"
  namespace  = kubernetes_namespace.lgtm.metadata[0].name
  repository = "https://grafana.github.io/helm-charts"
  chart      = "loki"
  timeout    = 900
  values = [templatefile("${path.module}/values/loki.yaml.tftpl", {
    account_name    = azurerm_storage_account.lgtm.name
    account_key     = azurerm_storage_account.lgtm.primary_access_key
    retention_hours = var.retention_hours
  })]
  depends_on = [azurerm_storage_container.c]
}

# ----------------------------------------------------------------------- Tempo
resource "helm_release" "tempo" {
  name       = "tempo"
  namespace  = kubernetes_namespace.lgtm.metadata[0].name
  repository = "https://grafana.github.io/helm-charts"
  chart      = "tempo"
  timeout    = 600
  values = [templatefile("${path.module}/values/tempo.yaml.tftpl", {
    account_name    = azurerm_storage_account.lgtm.name
    account_key     = azurerm_storage_account.lgtm.primary_access_key
    retention_hours = var.retention_hours
  })]
  depends_on = [azurerm_storage_container.c]
}

# ----------------------------------------------------------------------- Mimir
# Monolithic Mimir (-target=all) from a small local chart. The upstream
# mimir-distributed chart has no single-binary mode and wants ~6 GiB for its
# smallest topology — wrong shape for a two-node lab.
resource "helm_release" "mimir" {
  name      = "mimir"
  namespace = kubernetes_namespace.lgtm.metadata[0].name
  chart     = "${path.module}/charts/mimir-mono"
  timeout   = 600
  values = [templatefile("${path.module}/values/mimir.yaml.tftpl", {
    account_name    = azurerm_storage_account.lgtm.name
    account_key     = azurerm_storage_account.lgtm.primary_access_key
    retention_hours = var.retention_hours
  })]
  depends_on = [azurerm_storage_container.c]
}

# --------------------------------------------------------------------- Grafana
resource "random_password" "grafana_admin" {
  length  = 24
  special = false
}

resource "helm_release" "grafana" {
  name       = "grafana"
  namespace  = kubernetes_namespace.lgtm.metadata[0].name
  repository = "https://grafana.github.io/helm-charts"
  chart      = "grafana"
  timeout    = 600
  values = [templatefile("${path.module}/values/grafana.yaml.tftpl", {
    admin_password  = random_password.grafana_admin.result
    service_type    = var.grafana_service_type
    subscription_id = var.subscription_id
    cluster_name    = module.aks.cluster_name
  })]
  depends_on = [helm_release.loki, helm_release.tempo, helm_release.mimir]
}

# ------------------------------------------------------- blackbox (synthetics)
resource "helm_release" "blackbox" {
  name       = "blackbox"
  namespace  = kubernetes_namespace.monitoring.metadata[0].name
  repository = "https://prometheus-community.github.io/helm-charts"
  chart      = "prometheus-blackbox-exporter"
  timeout    = 300
  values     = [file("${path.module}/values/blackbox.yaml")]
}

# ------------------------------------------------- collectors (k8s-monitoring)
resource "helm_release" "k8s_monitoring" {
  name       = "k8s-monitoring"
  namespace  = kubernetes_namespace.monitoring.metadata[0].name
  repository = "https://grafana.github.io/helm-charts"
  chart      = "k8s-monitoring"
  version    = "3.8.12" # v4 changed the values schema (destinations map, feature names); pinned to the list schema used in values/
  timeout    = 600
  values = [templatefile("${path.module}/values/k8s-monitoring.yaml.tftpl", {
    cluster_name      = module.aks.cluster_name
    ns_lgtm           = local.ns_lgtm
    synthetic_targets = var.synthetic_targets
    cloud             = local.cloud
    gc                = local.cloud ? var.grafana_cloud : { prometheus_url = "", prometheus_user = "", loki_url = "", loki_user = "", tempo_url = "", tempo_user = "", token = "" }
  })]
  depends_on = [helm_release.loki, helm_release.tempo, helm_release.mimir, helm_release.blackbox]
}
