variable "provider_network" {
  description = "Provider network of the lab. Floating IPs are taken from the range first_ip to last_ip; the gateway is the router VM."
  type = object({
    cidr     = string
    gateway  = string
    first_ip = string
    last_ip  = string
  })

  validation {
    condition     = can(cidrhost(var.provider_network.cidr, 1))
    error_message = "cidr must be a network with prefix length, e.g. 203.0.113.0/24."
  }
}

variable "project_quota" {
  description = "Limits for all instances of the project together. Memory is the scarce resource, see docs/adr/0008."
  type = object({
    instances    = optional(number, 5)
    cores        = optional(number, 8)
    memory_mb    = optional(number, 6144)
    floating_ips = optional(number, 5)
  })
  default = {}
}

variable "project_password" {
  description = "Password of the project user. Comes from the environment, never from a file in plain text."
  type        = string
  sensitive   = true
  # OpenTofu never writes the value to the state or to a plan file.
  ephemeral = true

  validation {
    condition     = length(var.project_password) >= 20
    error_message = "At least 20 characters. See tofu/README.md for how to create the password."
  }
}

variable "project_password_version" {
  description = "Increase by one after changing the password. OpenTofu does not store the password, so it cannot notice the change itself."
  type        = number
  default     = 1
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
