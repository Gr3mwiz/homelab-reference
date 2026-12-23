variable "name" {
  description = "Name of the VM, also its hostname."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", var.name))
    error_message = "Use lower-case letters, digits and hyphens only."
  }
}

variable "node_name" {
  description = "Proxmox VE node the VM runs on."
  type        = string
}

variable "image_id" {
  description = "ID of the cloud image the disk is copied from, e.g. local:import/debian.qcow2."
  type        = string
}

variable "vendor_data_id" {
  description = "ID of the cloud-init file that installs the guest agent."
  type        = string
  default     = "local:snippets/vendor-data.yaml"
}

variable "cores" {
  description = "Number of CPU cores."
  type        = number
  default     = 2
}

variable "cpu_type" {
  description = "CPU type the VM sees. \"host\" passes everything through, which nested virtualization needs."
  type        = string
  default     = "x86-64-v2-AES"
}

variable "memory_mb" {
  description = "Memory in MiB."
  type        = number
  default     = 2048
}

variable "disk_size_gb" {
  description = "Size of the disk in GiB. Can grow later, but never shrink."
  type        = number
  default     = 10

  validation {
    condition     = var.disk_size_gb >= 3
    error_message = "The Debian cloud image needs at least 3 GiB."
  }
}

variable "datastore_id" {
  description = "Storage for the disk and the cloud-init drive."
  type        = string
  default     = "local-lvm"
}

variable "network_interfaces" {
  description = "Network cards of the VM, in order: the first one is eth0. Exactly one of them has the default gateway."
  type = list(object({
    # Bridge of the host this card is connected to, e.g. vmbr1.
    bridge = string
    # Address with prefix length, e.g. 198.51.100.10/24. Null = the card is
    # connected, but the VM has no address on it.
    ipv4_address = optional(string)
    ipv4_gateway = optional(string)
    # Only needed if another device recognizes the VM by its MAC address. It then
    # stays the same when the VM is created again.
    mac_address = optional(string)
  }))

  validation {
    condition     = alltrue([for nic in var.network_interfaces : can(cidrhost(nic.ipv4_address, 0)) if nic.ipv4_address != null])
    error_message = "ipv4_address: use the form 198.51.100.10/24."
  }

  validation {
    condition     = try(var.network_interfaces[0].ipv4_address != null, false)
    error_message = "The first network card needs an ipv4_address: Ansible connects to it."
  }

  # Addresses are matched to the cards by position, see main.tf.
  validation {
    condition = alltrue([
      for i, nic in var.network_interfaces : var.network_interfaces[i - 1].ipv4_address != null
      if i > 0 && nic.ipv4_address != null
    ])
    error_message = "Network cards without an ipv4_address must be at the end of the list."
  }

  validation {
    condition     = length([for nic in var.network_interfaces : nic if nic.ipv4_gateway != null]) == 1
    error_message = "Set ipv4_gateway on exactly one network card."
  }

  validation {
    condition = alltrue([
      for nic in var.network_interfaces :
      try(cidrhost(nic.ipv4_address, 0) == cidrhost("${nic.ipv4_gateway}/${split("/", nic.ipv4_address)[1]}", 0), false)
      if nic.ipv4_gateway != null
    ])
    error_message = "ipv4_gateway must be an address in the same network as ipv4_address."
  }

  # The second digit is even for addresses of a single device. Odd ones are for
  # groups of devices, and Proxmox VE rejects them.
  validation {
    condition = alltrue([
      for nic in var.network_interfaces : can(regex("^[0-9A-Fa-f][02468ACEace](:[0-9A-Fa-f]{2}){5}$", nic.mac_address))
      if nic.mac_address != null
    ])
    error_message = "mac_address: six pairs of hexadecimal digits separated by colons, the second digit must be even."
  }
}

variable "dns_servers" {
  description = "DNS servers of the VM. Empty = the ones of the host."
  type        = list(string)
  default     = []
}

variable "username" {
  description = "User that cloud-init creates, with sudo rights and without a password."
  type        = string
  default     = "ansible"
}

variable "ssh_public_keys" {
  description = "SSH public keys that may log in as this user."
  type        = list(string)

  validation {
    condition     = length(var.ssh_public_keys) > 0
    error_message = "Without a key nobody could log in."
  }
}
