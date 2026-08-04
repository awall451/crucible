# A single Linux VM on its own network, with cloud-init.
#
# Sized for the Azure free tier by default: Standard_B1s is covered for 750
# hours a month for 12 months, which is one machine running continuously. The
# public IP is NOT covered and bills ~$3.65/month regardless.
#
# The stack does not create the resource group. That is a privileged operation
# performed by a human via scripts/bootstrap.sh.

locals {
  extra_tags = {
    "teardown-deadline" = var.teardown_deadline
  }

  # Key material wins over a path: a build agent has no home directory to read
  # from, so CI passes TF_VAR_ssh_public_key directly.
  ssh_public_key = coalesce(
    var.ssh_public_key,
    try(file(pathexpand(var.ssh_public_key_path)), null),
  )
}

data "azurerm_resource_group" "this" {
  name = var.resource_group_name
}

module "network" {
  source = "../../modules/network"

  client              = var.client
  workload            = var.workload
  resource_group_name = data.azurerm_resource_group.this.name
  location            = var.location
  extra_tags          = local.extra_tags
}

module "vm" {
  source = "../../modules/vm"

  client              = var.client
  workload            = var.workload
  resource_group_name = data.azurerm_resource_group.this.name
  location            = var.location
  subnet_id           = module.network.node_subnet_id

  vm_size           = var.vm_size
  ssh_public_key    = local.ssh_public_key
  allowed_ssh_cidrs = var.allowed_ssh_cidrs
  assign_public_ip  = var.assign_public_ip
  cloud_init        = var.cloud_init_path == null ? null : file("${path.module}/${var.cloud_init_path}")
  os_disk_type      = var.os_disk_type
  os_disk_size_gb   = var.os_disk_size_gb

  extra_tags = local.extra_tags
}
