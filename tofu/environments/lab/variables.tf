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

variable "ssh_public_keys" {
  description = "SSH public keys that may log in to the VMs. Public keys only."
  type        = list(string)
}

variable "vms" {
  description = "VMs of the lab, by name. The addresses are real values, so the list lives in the private repository."
  type = map(object({
    cores = optional(number, 2)
    # "host" for VMs that run VMs themselves, such as OpenStack.
    cpu_type     = optional(string, "x86-64-v2-AES")
    memory_mb    = optional(number, 2048)
    disk_size_gb = optional(number, 10)
    # In order: the first one is eth0, and Ansible connects to its address.
    # Details in modules/vm/variables.tf.
    network_interfaces = list(object({
      bridge       = string
      ipv4_address = optional(string)
      ipv4_gateway = optional(string)
      mac_address  = optional(string)
    }))
    # Empty = the DNS servers of the host.
    dns_servers = optional(list(string), [])
    # Name of the VM that SSH connections go through, e.g. "rt01".
    jump_host = optional(string)
    # Ansible groups of this VM, e.g. ["monitoring"]. Letters, digits and underscores.
    groups = optional(set(string), [])
  }))
  default = {}

  validation {
    condition     = alltrue([for group in flatten([for vm in var.vms : tolist(vm.groups)]) : can(regex("^[a-z][a-z0-9_]*$", group))])
    error_message = "Group names: lower-case letters, digits and underscores, starting with a letter."
  }

  validation {
    condition     = alltrue([for vm in var.vms : length(vm.network_interfaces) > 0])
    error_message = "Every VM needs at least one entry in network_interfaces."
  }

  validation {
    condition     = alltrue([for vm in var.vms : try(vm.network_interfaces[0].ipv4_address != null, true)])
    error_message = "The first entry in network_interfaces needs an ipv4_address: Ansible connects to it."
  }

  validation {
    condition     = alltrue([for vm in var.vms : try(var.vms[vm.jump_host].jump_host == null, false) if vm.jump_host != null])
    error_message = "jump_host must be the name of another VM in this list that has no jump_host itself."
  }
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
