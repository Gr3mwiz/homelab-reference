# One Linux VM, created from a cloud image and set up by cloud-init.
resource "proxmox_virtual_environment_vm" "this" {
  name        = var.name
  description = "Managed by OpenTofu"
  tags        = ["opentofu"]
  node_name   = var.node_name

  # Start the VM together with the host.
  on_boot = true
  # Switch off instead of shutting down when the VM is destroyed: its disk is
  # deleted anyway.
  stop_on_destroy = true

  operating_system {
    type = "l26" # Linux
  }

  cpu {
    cores = var.cores
    type  = var.cpu_type
  }

  memory {
    dedicated = var.memory_mb
  }

  # A virtual disk controller with its own thread per disk.
  scsi_hardware = "virtio-scsi-single"

  disk {
    interface    = "scsi0"
    datastore_id = var.datastore_id
    import_from  = var.image_id
    size         = var.disk_size_gb
    iothread     = true
    # Return deleted blocks to the thin pool of the host.
    discard = "on"
    ssd     = true
  }

  # In the VM: eth0, eth1, ... in the order of the list. Cloud-init sets these
  # names, but only for cards with an address. The others keep the name the system
  # gives them (ens19 for the second card) and are switched off.
  dynamic "network_device" {
    for_each = var.network_interfaces
    content {
      bridge = network_device.value.bridge
      # Proxmox VE stores upper-case letters. Null = it picks a random address.
      mac_address = try(upper(network_device.value.mac_address), null)
    }
  }

  # Debian cloud images send the boot messages to the serial port.
  serial_device {}

  # The guest agent reports the IP address. vendor_data_id installs it on the
  # first boot; give up after five minutes instead of the default 15.
  agent {
    enabled = true
    timeout = "5m"
  }

  initialization {
    # On the same controller as the disk. The small kernel of the image does not
    # have drivers for every kind of drive.
    interface           = "scsi1"
    datastore_id        = var.datastore_id
    vendor_data_file_id = var.vendor_data_id

    # Key-based login only, no password is set.
    user_account {
      username = var.username
      keys     = var.ssh_public_keys
    }

    # Belongs to the network devices above by its position, so both blocks must
    # use the same list. Cards without an address come last and get no block:
    # Proxmox VE does not store an empty one, so every plan would show a change.
    dynamic "ip_config" {
      for_each = [for nic in var.network_interfaces : nic if nic.ipv4_address != null]
      content {
        ipv4 {
          address = ip_config.value.ipv4_address
          gateway = ip_config.value.ipv4_gateway
        }
      }
    }

    # Without this block the VM gets the DNS servers of the host.
    dynamic "dns" {
      for_each = length(var.dns_servers) > 0 ? [var.dns_servers] : []
      content {
        servers = dns.value
      }
    }
  }

  lifecycle {
    # The image is only copied when the VM is created. A newer image must not
    # touch existing VMs.
    ignore_changes = [disk[0].import_from]
  }
}
