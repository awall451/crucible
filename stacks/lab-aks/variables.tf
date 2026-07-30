variable "subscription_id" {
  description = "Azure subscription ID."
  type        = string
}

variable "client" {
  description = "Client short name, used in resource names and tags."
  type        = string
}

variable "workload" {
  description = "Workload name. Second half of the <type>-<client>-<workload> convention."
  type        = string
  default     = "lab"
}

variable "resource_group_name" {
  description = "Pre-existing resource group. Created by scripts/bootstrap.sh, not by this stack."
  type        = string
}

variable "location" {
  description = "Azure region. Must be permitted by any allowed-locations policy on the resource group."
  type        = string
  default     = "eastus2"
}

variable "node_count" {
  description = "Node count. Every node bills hourly for as long as the cluster exists."
  type        = number
  default     = 2
}

variable "vm_size" {
  description = "Node VM size. Must satisfy any allowed-SKUs policy on the resource group."
  type        = string
  default     = "Standard_B2s"
}

variable "teardown_deadline" {
  description = "Date this lab must be destroyed by, recorded as a tag so the deadline is visible in the portal and in cost reports."
  type        = string
}
