variable "client" {
  description = "Client or organization short name. Used in every resource name and tag."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,22}[a-z0-9]$", var.client))
    error_message = "client must be 3-24 characters, lowercase alphanumeric or hyphen, and may not start or end with a hyphen."
  }
}

variable "workload" {
  description = "What these secrets are for."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,22}[a-z0-9]$", var.workload))
    error_message = "workload must be 2-24 characters, lowercase alphanumeric or hyphen, and may not start or end with a hyphen."
  }
}

variable "resource_group_name" {
  description = "Resource group. Must already exist."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "name_suffix" {
  description = "Suffix appended to the vault name. Key Vault names are GLOBALLY unique across all of Azure and limited to 24 characters, so a short random or organizational suffix avoids collisions with names other tenants already took."
  type        = string
  default     = ""

  validation {
    condition     = can(regex("^[a-z0-9]{0,6}$", var.name_suffix))
    error_message = "name_suffix must be 0-6 lowercase alphanumeric characters."
  }
}

variable "purge_protection_enabled" {
  description = <<-EOT
    Purge protection. Defaults to FALSE, which is wrong for production and
    right for everything disposable.

    When enabled it CANNOT be turned off, and a deleted vault cannot be purged
    early -- it occupies its globally unique name for the full retention window
    (7-90 days) whatever you do. On a lab that is rebuilt often, that means
    `terraform destroy` followed by `terraform apply` fails, because the name is
    still held by the soft-deleted vault.

    Enable it for anything holding secrets whose loss would matter.
  EOT
  type        = bool
  default     = false
}

variable "soft_delete_retention_days" {
  description = "Days a deleted vault is recoverable. 7 is the minimum and the right choice for a lab; a deleted vault holds its globally unique name for this long."
  type        = number
  default     = 7

  validation {
    condition     = var.soft_delete_retention_days >= 7 && var.soft_delete_retention_days <= 90
    error_message = "soft_delete_retention_days must be between 7 and 90."
  }
}

variable "allowed_ip_rules" {
  description = "Public IP CIDRs allowed to reach the vault. Empty means no network restriction, which is the default because locking a vault down before its consumers exist is a reliable way to lock yourself out."
  type        = list(string)
  default     = []
}

variable "create_workload_identity" {
  description = "Create a user-assigned managed identity for workloads to authenticate as."
  type        = bool
  default     = true
}

variable "oidc_issuer_url" {
  description = "AKS OIDC issuer URL, from the aks module's oidc_issuer_url output. Set it to federate a Kubernetes service account with the managed identity, so pods get tokens with no stored credential at all. null skips federation."
  type        = string
  default     = null
}

variable "federated_service_accounts" {
  description = "Kubernetes service accounts to federate, as a map of name => { namespace, service_account }. Requires oidc_issuer_url."
  type = map(object({
    namespace       = string
    service_account = string
  }))
  default = {}
}

variable "managed_by" {
  description = "Value of the managed-by tag."
  type        = string
  default     = "wards-agent"
}

variable "extra_tags" {
  description = "Additional tags merged over the conventional ones."
  type        = map(string)
  default     = {}
}
