variable "name" {
  description = "Base name for network resources, e.g. sigilworks-lab."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group the network lands in. Must already exist."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "vnet_cidr" {
  description = "Address space for the virtual network."
  type        = string
  default     = "10.42.0.0/16"
}

variable "node_subnet_cidr" {
  description = "Subnet for AKS node NICs. With overlay networking, pods do not consume addresses here."
  type        = string
  default     = "10.42.0.0/20"
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}
