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

variable "bridge" {
  description = "Bridge of the host the VM is connected to."
  type        = string
  default     = "vmbr0"
}

variable "ipv4_address" {
  description = "Address with prefix length, e.g. 192.0.2.50/24, or \"dhcp\"."
  type        = string
  default     = "dhcp"

  validation {
    condition     = var.ipv4_address == "dhcp" || can(cidrhost(var.ipv4_address, 0))
    error_message = "Use the form 192.0.2.50/24, or dhcp."
  }
}

variable "ipv4_gateway" {
  description = "Default gateway. Required with a fixed address, not allowed with dhcp."
  type        = string
  default     = null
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
