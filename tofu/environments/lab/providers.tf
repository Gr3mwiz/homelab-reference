# The API token is not set here on purpose: the provider reads it from the
# environment variable PROXMOX_VE_API_TOKEN (see tofu/README.md). The TLS
# certificate of the host is always verified, so there is no "insecure" option.
provider "proxmox" {
  endpoint = var.proxmox_endpoint
}
