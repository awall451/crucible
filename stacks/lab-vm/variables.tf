variable "subscription_id" {
  description = "Azure subscription ID."
  type        = string
}

variable "client" {
  description = "Client short name, used in resource names and tags."
  type        = string
}

variable "workload" {
  description = "Workload name."
  type        = string
  default     = "vm"
}

variable "resource_group_name" {
  description = "Pre-existing resource group. Created by scripts/bootstrap.sh, not by this stack."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
  default     = "eastus2"
}

variable "vm_size" {
  description = "VM size. Standard_B1s is free-tier eligible (750 hours/month for 12 months). Standalone VMs ARE subject to allowed-SKU policy."
  type        = string
  default     = "Standard_B1s"
}

variable "ssh_public_key_path" {
  description = "Path to your SSH public key. Password authentication is disabled, so this is the only way in."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "allowed_ssh_cidrs" {
  description = "Source CIDRs allowed to reach SSH. No default anywhere in this stack. Find yours with: curl -s ifconfig.me"
  type        = list(string)
}

variable "assign_public_ip" {
  description = "Assign a public IP (~$3.65/month, NOT covered by the free tier)."
  type        = bool
  default     = true
}

variable "cloud_init_path" {
  description = "Path to a cloud-init file, relative to this stack directory. null for none. Changing the file's contents REPLACES the machine."
  type        = string
  default     = "../../cloud-init/docker-host.yaml"
}

variable "os_disk_type" {
  description = "Managed disk type. Premium_LRS at 64 GiB is the free-tier P6."
  type        = string
  default     = "StandardSSD_LRS"
}

variable "os_disk_size_gb" {
  description = "OS disk size in GiB."
  type        = number
  default     = 30
}

variable "teardown_deadline" {
  description = "Date this stack must be destroyed by, tagged onto every resource. Use a far-future date for something intended to persist."
  type        = string
}
