# A module only names the provider and the oldest version it works with. The
# environment that uses the module decides on the exact version.
terraform {
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = ">= 0.127.0"
    }
  }
}
