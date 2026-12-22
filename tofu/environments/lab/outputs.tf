output "proxmox_version" {
  description = "Version of Proxmox VE reported by the API."
  value       = data.proxmox_version.this.version
}

output "vm_addresses" {
  description = "IPv4 address of each VM, reported by its guest agent."
  value       = { for name, vm in module.vm : name => vm.ipv4_address }
}
