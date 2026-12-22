variable "proxmox_endpoint" {
  description = "URL of the Proxmox VE API, with port and without a path, e.g. https://192.0.2.10:8006/."
  type        = string

  validation {
    condition     = can(regex("^https://[^/]+:[0-9]+/?$", var.proxmox_endpoint))
    error_message = "Use the form https://<address>:8006/, without /api2/json."
  }
}
