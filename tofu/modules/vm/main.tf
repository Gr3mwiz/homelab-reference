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

  network_device {
    bridge = var.bridge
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

    ip_config {
      ipv4 {
        address = var.ipv4_address
        gateway = var.ipv4_gateway
      }
    }
  }

  lifecycle {
    # The image is only copied when the VM is created. A newer image must not
    # touch existing VMs.
    ignore_changes = [disk[0].import_from]

    precondition {
      condition     = (var.ipv4_address == "dhcp") == (var.ipv4_gateway == null)
      error_message = "VM ${var.name}: set ipv4_gateway for a fixed address, and leave it out for dhcp."
    }
  }
}
