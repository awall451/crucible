# Module: `keyvault`

A Key Vault using RBAC authorization, plus an optional user-assigned managed identity federated to Kubernetes service accounts — so workloads reach secrets with **no credential stored anywhere**: not in the cluster, not in Git, not in a pipeline variable.

This is the piece that completes the [wards](https://github.com/awall451/wards) story. Wards scopes what an identity may do; this removes the stored secret that identity would otherwise need.

## Usage

```hcl
module "keyvault" {
  source = "git::https://github.com/awall451/crucible.git//modules/keyvault?ref=v0.4.0"

  client              = "acme"
  workload            = "timelog"
  resource_group_name = "rg-acme-timelog"
  location            = "eastus2"
  name_suffix         = "a1b2"          # vault names are globally unique

  # Federate a Kubernetes service account with the managed identity
  oidc_issuer_url = module.aks.oidc_issuer_url
  federated_service_accounts = {
    api = { namespace = "demo", service_account = "timelog-api" }
  }
}
```

Then on the Kubernetes side:

```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: timelog-api
  namespace: demo
  annotations:
    azure.workload.identity/client-id: <workload_identity_client_id>
---
# pod spec
  labels:
    azure.workload.identity/use: "true"
  serviceAccountName: timelog-api
```

The pod receives a projected token, exchanges it for an Azure token, and reads the vault. Nothing to rotate, nothing to leak.

## Granting access is a human step

This module **does not create role assignments.** RBAC writes are privileged operations that a warded agent cannot perform, and quietly granting permissions is exactly what you do not want automation doing.

The module outputs the command instead:

```bash
terraform output -raw grant_secrets_user_command
```

which produces:

```bash
az role assignment create \
  --assignee-object-id <principal-id> \
  --assignee-principal-type ServicePrincipal \
  --role 'Key Vault Secrets User' \
  --scope <vault-id>
```

You will also need a role on the vault yourself before you can add secrets — with `rbac_authorization_enabled`, creating the vault does not grant you access to its contents:

```bash
az role assignment create \
  --assignee "$(az ad signed-in-user show --query id -o tsv)" \
  --role 'Key Vault Secrets Officer' \
  --scope "$(terraform output -raw vault_id)"
```

## Cost

Effectively nothing: **$0.03 per 10,000 operations**, no hourly charge. A vault with a handful of secrets read by a few pods costs cents per year. There is no cost reason to avoid one.

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `client` | string | **required** | Short name for names and tags. |
| `workload` | string | **required** | What the secrets are for. |
| `resource_group_name` | string | **required** | Must already exist. |
| `location` | string | **required** | Azure region. |
| `name_suffix` | string | `""` | 0–6 chars. Vault names are **globally unique**. |
| `purge_protection_enabled` | bool | `false` | See below — irreversible. |
| `soft_delete_retention_days` | number | `7` | Minimum 7. A deleted vault holds its name this long. |
| `allowed_ip_rules` | list(string) | `[]` | Empty = no network restriction. |
| `create_workload_identity` | bool | `true` | User-assigned managed identity. |
| `oidc_issuer_url` | string | `null` | From the `aks` module. Enables federation. |
| `federated_service_accounts` | map(object) | `{}` | `name => {namespace, service_account}`. |

## Outputs

| Name | Description |
|---|---|
| `vault_id`, `vault_name`, `vault_uri` | The vault. |
| `workload_identity_client_id` | Goes on the service account annotation. |
| `workload_identity_principal_id` | What a role assignment targets. |
| `grant_secrets_user_command` | Ready-to-run RBAC command. |

## Two traps worth knowing

**`purge_protection_enabled` cannot be turned off.** Once true, it is permanent for that vault, and a deleted vault cannot be purged early — it holds its **globally unique name** for the full retention window regardless of what you do. On a lab that gets rebuilt, `destroy` followed by `apply` then fails because the name is taken by your own soft-deleted vault. Default is `false` for that reason; enable it for anything whose loss would matter.

**Vault names are globally unique across all of Azure**, capped at 24 characters. `kv-acmetimelog` may already belong to a stranger. That is what `name_suffix` is for, and why the module truncates rather than failing at 25 characters.

**RBAC, not access policies.** Access policies are per-vault ACLs living outside Azure's normal permission model, so anything auditing role assignments cannot see them. RBAC keeps vault access visible to the same tooling that governs everything else.
