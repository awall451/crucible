variable "name" {
  description = "Base name for the cluster, e.g. sigilworks-lab."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group the cluster lands in. Must already exist."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "node_subnet_id" {
  description = "Subnet ID for node NICs."
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes minor version. null lets AKS pick its current default."
  type        = string
  default     = null
}

variable "node_count" {
  description = "Fixed node count. Autoscaling is deliberately off so the bill is predictable."
  type        = number
  default     = 2

  validation {
    condition     = var.node_count >= 1 && var.node_count <= 5
    error_message = "node_count must be between 1 and 5. This is a lab, not a fleet."
  }
}

variable "vm_size" {
  description = "Node VM size. Must be permitted by the wards allowed-SKUs policy on this resource group."
  type        = string
  default     = "Standard_B2s"
}

variable "os_disk_size_gb" {
  description = "Managed OS disk size per node. 30 is the AKS minimum."
  type        = number
  default     = 32
}

variable "pod_cidr" {
  description = "Overlay CIDR for pods. Never routed in the VNet, so it may overlap other networks."
  type        = string
  default     = "10.244.0.0/16"
}

variable "service_cidr" {
  description = "CIDR for ClusterIP services. Must not overlap the VNet."
  type        = string
  default     = "10.0.0.0/16"
}

variable "dns_service_ip" {
  description = "kube-dns address. Must sit inside service_cidr."
  type        = string
  default     = "10.0.0.10"
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}
