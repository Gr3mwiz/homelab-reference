output "proxmox_version" {
  description = "Version of Proxmox VE reported by the API."
  value       = data.proxmox_version.this.version
}
