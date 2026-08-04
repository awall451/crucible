variable "client" {
  description = "Client or organization short name. Used in every resource name and tag. No default: a missing client name must fail the plan rather than silently tag resources as someone else's."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,22}[a-z0-9]$", var.client))
    error_message = "client must be 3-24 characters, lowercase alphanumeric or hyphen, and may not start or end with a hyphen."
  }
}

variable "workload" {
  description = "What this machine is for, e.g. timelog, jumpbox, runner."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,22}[a-z0-9]$", var.workload))
    error_message = "workload must be 2-24 characters, lowercase alphanumeric or hyphen, and may not start or end with a hyphen."
  }
}

variable "resource_group_name" {
  description = "Resource group the machine lands in. Must already exist."
  type        = string
}

variable "location" {
  description = "Azure region, e.g. eastus2."
  type        = string
}

variable "subnet_id" {
  description = "Subnet ID for the network interface, from the network module."
  type        = string
}

variable "vm_size" {
  description = "VM size. Standard_B1s is covered by the 12-month Azure free-tier allowance (750 hours/month, one VM). Unlike AKS node pools, standalone VMs ARE subject to any allowed-SKU policy on the resource group."
  type        = string
  default     = "Standard_B1s"
}

variable "admin_username" {
  description = "Local administrator account name. Avoid 'admin' and 'root'; Azure rejects both."
  type        = string
  default     = "azureuser"

  validation {
    condition     = !contains(["admin", "administrator", "root", "azureadmin"], lower(var.admin_username))
    error_message = "admin_username may not be admin, administrator, root, or azureadmin -- Azure reserves these."
  }
}

variable "ssh_public_key" {
  description = "SSH public key material (the contents of an id_*.pub file, not a path). Password authentication is disabled, so this is the only way in. Pass with file(\"~/.ssh/id_ed25519.pub\")."
  type        = string

  validation {
    condition     = can(regex("^(ssh-rsa|ssh-ed25519|ecdsa-sha2-)", trimspace(var.ssh_public_key)))
    error_message = "ssh_public_key must be public key material starting with ssh-rsa, ssh-ed25519 or ecdsa-sha2-. A private key or a file path will not work."
  }
}

variable "allowed_ssh_cidrs" {
  description = "Source CIDRs permitted to reach SSH. Required, with no default, and 0.0.0.0/0 is rejected: an internet-exposed SSH port is found by scanners within hours. Use your own address, e.g. [\"203.0.113.4/32\"]."
  type        = list(string)

  validation {
    condition     = length(var.allowed_ssh_cidrs) > 0
    error_message = "allowed_ssh_cidrs must list at least one CIDR. There is no safe default."
  }

  validation {
    condition = !anytrue([
      for c in var.allowed_ssh_cidrs : contains(["0.0.0.0/0", "::/0", "*", "Internet", "Any"], trimspace(c))
    ])
    error_message = "allowed_ssh_cidrs may not open SSH to the entire internet. Narrow it to the addresses that actually need access."
  }
}

variable "assign_public_ip" {
  description = "Give the machine a public IP. A Standard static IP bills about $3.65/month and is NOT covered by the free tier. Set false for machines reached over a private network or a bastion."
  type        = bool
  default     = true
}

variable "cloud_init" {
  description = "cloud-init content, passed as custom_data. null means none. NOTE: changing this REPLACES the machine -- Azure cannot update custom_data in place. Limit is 64 KB before base64 encoding."
  type        = string
  default     = null

  validation {
    condition     = var.cloud_init == null || length(var.cloud_init) <= 65536
    error_message = "cloud_init exceeds the 64 KB custom_data limit."
  }
}

variable "os_disk_size_gb" {
  description = "OS disk size in GiB. Set 64 with os_disk_type Premium_LRS to land on a P6 disk, which the 12-month Azure free tier covers (two of them)."
  type        = number
  default     = 30
}

variable "os_disk_type" {
  description = "Managed disk type. StandardSSD_LRS is the sane default. Standard_LRS (HDD) is cheaper still. Premium_LRS IS supported on B-series 's' sizes such as B1s, and a 64 GiB Premium disk (P6) is what the free tier covers."
  type        = string
  default     = "StandardSSD_LRS"

  validation {
    condition     = contains(["Standard_LRS", "StandardSSD_LRS", "Premium_LRS"], var.os_disk_type)
    error_message = "os_disk_type must be Standard_LRS, StandardSSD_LRS, or Premium_LRS."
  }
}

variable "source_image" {
  description = "Marketplace image. Defaults to Ubuntu 24.04 LTS, which supports cloud-init. Not every marketplace image does; on one that does not, cloud_init is silently ignored."
  type = object({
    publisher = string
    offer     = string
    sku       = string
    version   = string
  })
  default = {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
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
