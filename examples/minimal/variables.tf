variable "subscription_id" {
  description = "Azure subscription ID."
  type        = string
}

variable "client" {
  description = "Client short name, used in resource names and tags."
  type        = string
}

variable "workload" {
  description = "Workload name, e.g. platform."
  type        = string
  default     = "platform"
}

variable "resource_group_name" {
  description = "Pre-existing resource group."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
  default     = "eastus2"
}
