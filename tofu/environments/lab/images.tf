# Debian cloud image the VMs are created from. How to update: tofu/README.md.
locals {
  # Build and checksum belong together, always change both.
  debian_13_build  = "20261209-2687"
  debian_13_sha512 = "5edd7292735159fc16780bd3a4316e35a3efd1cfd0bf4f8696ebb59142c764d793a4b274bbae704c7cf63b8de8dc8bff03ac8ec2c4f6e1d5e7bd0d13607afb9b"
  # genericcloud: small kernel with drivers for virtual hardware only.
  debian_13_file = "debian-13-genericcloud-amd64-${local.debian_13_build}.qcow2"
}

resource "proxmox_download_file" "debian_13" {
  node_name    = var.proxmox_node
  datastore_id = "local"
  # "import": disk image that VMs can copy their disk from.
  content_type = "import"

  url                = "https://cloud.debian.org/images/cloud/trixie/${local.debian_13_build}/${local.debian_13_file}"
  file_name          = local.debian_13_file
  checksum           = local.debian_13_sha512
  checksum_algorithm = "sha512"

  # Do not compare the size with the download server on every run. The build
  # never changes, and Debian removes old builds at some point.
  overwrite = false
}
