variable "subscription_id" {
  description = "Azure subscription ID."
  type        = string
}

variable "resource_group_name" {
  description = "Pre-existing resource group for the lab. Created by scripts/bootstrap.sh, not by this stack."
  type        = string
  default     = "rg-sigilworks-lab"
}

variable "location" {
  description = "Azure region. Must be permitted by the wards allowed-locations policy."
  type        = string
  default     = "eastus2"
}

variable "name" {
  description = "Base name for lab resources."
  type        = string
  default     = "sigilworks-lab"
}

variable "node_count" {
  description = "Node count. Each Standard_B2s node is roughly $0.042/hr; see README for the full estimate."
  type        = number
  default     = 2
}

variable "vm_size" {
  description = "Node VM size. Constrained by the wards allowed-SKUs policy on this resource group."
  type        = string
  default     = "Standard_B2s"
}

variable "teardown_deadline" {
  description = "Date this lab must be destroyed by, recorded as a tag so the deadline is visible in the portal."
  type        = string
  default     = "2026-08-19"
}
