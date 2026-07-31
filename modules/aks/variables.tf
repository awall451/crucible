variable "client" {
  description = "Client or organization short name. Used in every resource name and tag. No default: a missing client name must fail the plan rather than silently tag resources as someone else's."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,22}[a-z0-9]$", var.client))
    error_message = "client must be 3-24 characters, lowercase alphanumeric or hyphen, and may not start or end with a hyphen."
  }
}

variable "workload" {
  description = "What this cluster is for, e.g. lab, platform. Second half of the <type>-<client>-<workload> naming convention."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,22}[a-z0-9]$", var.workload))
    error_message = "workload must be 2-24 characters, lowercase alphanumeric or hyphen, and may not start or end with a hyphen."
  }
}

variable "resource_group_name" {
  description = "Resource group the cluster lands in. Must already exist."
  type        = string
}

variable "location" {
  description = "Azure region, e.g. eastus2."
  type        = string
}

variable "node_subnet_id" {
  description = "Subnet ID for node NICs, from the network module."
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes minor version. null lets AKS pick its current default."
  type        = string
  default     = null
}

variable "sku_tier" {
  description = "Control plane tier. Free has no uptime SLA and no charge; Standard adds an SLA and a per-cluster hourly cost. Free is correct for labs and non-production."
  type        = string
  default     = "Free"

  validation {
    condition     = contains(["Free", "Standard", "Premium"], var.sku_tier)
    error_message = "sku_tier must be one of: Free, Standard, Premium."
  }
}

variable "node_count" {
  description = "Node count when autoscaling is disabled. Each node bills hourly for as long as the cluster exists."
  type        = number
  default     = 2
}

variable "auto_scaling_enabled" {
  description = "Enable the cluster autoscaler. Off by default so a fixed node count means a predictable hourly rate."
  type        = bool
  default     = false
}

variable "min_node_count" {
  description = "Minimum nodes when autoscaling is enabled. Ignored otherwise."
  type        = number
  default     = null
}

variable "max_node_count" {
  description = "Maximum nodes when autoscaling is enabled. This is the ceiling on your hourly compute bill. Ignored otherwise."
  type        = number
  default     = null
}

variable "vm_size" {
  description = "Node VM size. Defaults to the most widely available small AKS size rather than the cheapest, because B-series is frequently not offered for AKS and fails at create time with a 400. See the module README for cheaper alternatives and how to check availability in your region."
  type        = string
  default     = "Standard_D2s_v3"
}

variable "os_disk_size_gb" {
  description = "Managed OS disk size per node. 30 is the AKS minimum."
  type        = number
  default     = 32
}

variable "network_policy" {
  description = "Network policy engine: calico, azure, or cilium. Cilium requires network_data_plane cilium and is not wired here."
  type        = string
  default     = "calico"
}

variable "pod_cidr" {
  description = "Overlay CIDR for pods. Not routed in the VNet, so it may overlap other networks."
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
