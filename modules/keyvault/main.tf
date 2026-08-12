data "azurerm_client_config" "current" {}

locals {
  name = "${var.client}-${var.workload}"

  # Key Vault names are globally unique and capped at 24 characters.
  vault_name = substr("kv-${replace(local.name, "-", "")}${var.name_suffix}", 0, 24)

  tags = merge(
    {
      "managed-by" = var.managed_by
      "client"     = var.client
      "workload"   = var.workload
    },
    var.extra_tags,
  )

  federations = var.oidc_issuer_url == null ? {} : var.federated_service_accounts
}

resource "azurerm_key_vault" "this" {
  name                = local.vault_name
  resource_group_name = var.resource_group_name
  location            = var.location
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = "standard"
  tags                = local.tags

  # RBAC rather than access policies. Access policies are per-vault ACLs that
  # live outside Azure's normal permission model, so they are invisible to
  # anything auditing role assignments.
  rbac_authorization_enabled = true

  purge_protection_enabled   = var.purge_protection_enabled
  soft_delete_retention_days = var.soft_delete_retention_days

  dynamic "network_acls" {
    for_each = length(var.allowed_ip_rules) > 0 ? [1] : []
    content {
      default_action = "Deny"
      bypass         = "AzureServices"
      ip_rules       = var.allowed_ip_rules
    }
  }
}

# A workload identity a pod or VM authenticates as. Creating the identity is an
# ordinary resource operation; GRANTING it access to the vault is an RBAC role
# assignment, which is a privileged operation a warded agent cannot perform.
# See the module README for the commands.
resource "azurerm_user_assigned_identity" "workload" {
  count = var.create_workload_identity ? 1 : 0

  name                = "id-${local.name}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = local.tags
}

# Federates a Kubernetes service account with the managed identity. The pod
# receives a projected token, exchanges it for an Azure token, and reaches the
# vault with no secret stored anywhere -- not in the cluster, not in Git, not
# in a pipeline variable.
resource "azurerm_federated_identity_credential" "this" {
  for_each = var.create_workload_identity ? local.federations : {}

  name                = "fed-${each.key}"
  resource_group_name = var.resource_group_name
  parent_id           = azurerm_user_assigned_identity.workload[0].id
  audience            = ["api://AzureADTokenExchange"]
  issuer              = var.oidc_issuer_url
  subject             = "system:serviceaccount:${each.value.namespace}:${each.value.service_account}"
}
