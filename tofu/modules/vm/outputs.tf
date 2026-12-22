output "vm_id" {
  description = "Number of the VM in Proxmox VE."
  value       = proxmox_virtual_environment_vm.this.vm_id
}

output "ipv4_address" {
  description = "First IPv4 address reported by the guest agent, without the loopback interface. Null if there is none yet."
  value = try([
    for address in flatten(proxmox_virtual_environment_vm.this.ipv4_addresses) : address
    if !startswith(address, "127.")
  ][0], null)
}

output "username" {
  description = "User to log in with."
  value       = var.username
}
