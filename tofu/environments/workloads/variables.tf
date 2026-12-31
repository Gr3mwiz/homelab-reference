variable "network_cidr" {
  description = "Network of the instances. Only visible inside the project, but must not overlap with the networks in docs/network.md."
  type        = string

  validation {
    condition     = can(cidrhost(var.network_cidr, 1))
    error_message = "Use a network with prefix length, e.g. <address>/24."
  }
}

variable "dns_servers" {
  description = "DNS servers of the instances: the address of the router VM in the provider network."
  type        = list(string)
}

variable "ssh_networks" {
  description = "Networks that may log in to the instances with SSH and ping them. Only the router VM, because it is the jump host."
  type        = list(string)

  validation {
    condition     = !contains(var.ssh_networks, "0.0.0.0/0")
    error_message = "Do not open SSH to every address."
  }
}

variable "metrics_networks" {
  description = "Networks that may read the metrics of the instances (port 9100): the address of the monitoring VM in the lab. Empty = nobody."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for network in var.metrics_networks : can(cidrhost(network, 0)) && network != "0.0.0.0/0"])
    error_message = "Use networks with prefix length, e.g. <address>/32, and do not open the metrics to every address."
  }
}

variable "ssh_public_keys" {
  description = "SSH public keys that may log in to the instances. Public keys only."
  type        = list(string)

  validation {
    condition     = length(var.ssh_public_keys) > 0
    error_message = "Without a key nobody can log in, because the instances have no password."
  }
}

variable "instances" {
  description = "Instances by name. Each one gets a floating IP. Flavors and limits are set in environments/openstack."
  type = map(object({
    flavor = optional(string, "lab.small")
  }))
  default = {}
}

# The next two have no default on purpose: without them OpenTofu stops, instead
# of creating a state in the wrong place. scripts/tofu-openstack.sh sets both.
variable "state_path" {
  description = "Absolute path of the state file. It belongs in the private repository."
  type        = string
}

variable "state_passphrase" {
  description = "Passphrase the state is encrypted with, at least 16 characters. Comes from the environment, never from a file in plain text."
  type        = string
  sensitive   = true
}
