variable "client" {
  description = "Client or organization short name. Used in every resource name and tag. No default: a missing client name must fail the plan rather than silently tag resources as someone else's."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,22}[a-z0-9]$", var.client))
    error_message = "client must be 3-24 characters, lowercase alphanumeric or hyphen, and may not start or end with a hyphen."
  }
}

variable "workload" {
  description = "What this network is for, e.g. lab, platform, timelog. Second half of the <type>-<client>-<workload> naming convention."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,22}[a-z0-9]$", var.workload))
    error_message = "workload must be 2-24 characters, lowercase alphanumeric or hyphen, and may not start or end with a hyphen."
  }
}

variable "resource_group_name" {
  description = "Resource group the network lands in. Must already exist; creating resource groups is a privileged operation performed by a human."
  type        = string
}

variable "location" {
  description = "Azure region, e.g. eastus2."
  type        = string
}

variable "vnet_cidr" {
  description = "Address space for the virtual network."
  type        = string
  default     = "10.42.0.0/16"
}

variable "node_subnet_cidr" {
  description = "Subnet for AKS node NICs. With overlay networking, pods do not consume addresses here, so this can be small."
  type        = string
  default     = "10.42.0.0/20"
}

variable "managed_by" {
  description = "Value of the managed-by tag. Defaults to the wards agent identity convention."
  type        = string
  default     = "wards-agent"
}

variable "extra_tags" {
  description = "Additional tags merged over the conventional ones."
  type        = map(string)
  default     = {}
}
