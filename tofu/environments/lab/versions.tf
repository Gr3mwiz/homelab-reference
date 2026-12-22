terraform {
  # The exact OpenTofu version is pinned in .mise.toml.
  required_version = "~> 1.13"

  required_providers {
    proxmox = {
      source = "bpg/proxmox"
      # Patch releases only: before 1.0, minor releases of this provider contain
      # breaking changes. The exact version is in .terraform.lock.hcl.
      version = "~> 0.127.0"
    }
  }
}
