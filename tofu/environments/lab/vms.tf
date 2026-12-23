# All VMs of the lab, one per entry in var.vms. Removing an entry deletes the VM.
module "vm" {
  source   = "../../modules/vm"
  for_each = var.vms

  name            = each.key
  node_name       = var.proxmox_node
  image_id        = proxmox_download_file.debian_13.id
  ssh_public_keys = var.ssh_public_keys

  cores        = each.value.cores
  cpu_type     = each.value.cpu_type
  memory_mb    = each.value.memory_mb
  disk_size_gb = each.value.disk_size_gb

  network_interfaces = each.value.network_interfaces
  dns_servers        = each.value.dns_servers
}
