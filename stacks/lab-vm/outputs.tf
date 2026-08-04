output "resource_group_name" {
  description = "Resource group holding the stack. Read by apply.sh and destroy.sh."
  value       = data.azurerm_resource_group.this.name
}

output "vm_name" {
  description = "Name of the virtual machine."
  value       = module.vm.vm_name
}

output "public_ip" {
  description = "Public IP, or null when not assigned."
  value       = module.vm.public_ip
}

output "private_ip" {
  description = "Private IP on the subnet."
  value       = module.vm.private_ip
}

output "ssh_command" {
  description = "Ready-to-paste SSH command."
  value       = module.vm.ssh_command
}

output "teardown_deadline" {
  description = "Destroy this stack on or before this date."
  value       = var.teardown_deadline
}
