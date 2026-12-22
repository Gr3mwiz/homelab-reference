variable "proxmox_endpoint" {
  description = "URL of the Proxmox VE API, with port and without a path, e.g. https://192.0.2.10:8006/."
  type        = string

  validation {
    condition     = can(regex("^https://[^/]+:[0-9]+/?$", var.proxmox_endpoint))
    error_message = "Use the form https://<address>:8006/, without /api2/json."
  }
}

variable "proxmox_node" {
  description = "Name of the Proxmox VE node, as shown in the web UI, e.g. pve01."
  type        = string
}

# The next two have no default on purpose: without them OpenTofu stops, instead
# of creating a state in the wrong place. scripts/tofu-lab.sh sets both.
variable "state_path" {
  description = "Absolute path of the state file. It belongs in the private repository."
  type        = string
}

variable "state_passphrase" {
  description = "Passphrase the state is encrypted with, at least 16 characters. Comes from the environment, never from a file in plain text."
  type        = string
  sensitive   = true
}
