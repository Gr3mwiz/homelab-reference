output "proxmox_version" {
  description = "Version of Proxmox VE reported by the API."
  value       = data.proxmox_version.this.version
}

output "vm_addresses" {
  description = "IPv4 address of each VM, reported by its guest agent."
  value       = { for name, vm in module.vm : name => vm.ipv4_address }
}

locals {
  # Address of the first network card of each VM, without the prefix length.
  vm_hosts = { for name, vm in var.vms : name => split("/", vm.network_interfaces[0].ipv4_address)[0] }
}

# Ansible reads JSON as an inventory, so this output can be used directly:
# see tofu/README.md.
output "ansible_inventory" {
  description = "The VMs as an Ansible inventory: all of them in the group \"vms\", plus the groups set in var.vms."
  value = merge(
    {
      vms = {
        hosts = {
          for name, vm in module.vm : name => merge(
            {
              ansible_host = local.vm_hosts[name]
              ansible_user = vm.username
            },
            # Networks behind a router VM: SSH goes through that VM.
            var.vms[name].jump_host == null ? {} : {
              ansible_ssh_common_args = "-o ProxyJump=${module.vm[var.vms[name].jump_host].username}@${local.vm_hosts[var.vms[name].jump_host]}"
            }
          )
        }
      }
    },
    {
      for group in distinct(flatten([for vm in var.vms : tolist(vm.groups)])) : group => {
        hosts = { for name, vm in var.vms : name => {} if contains(vm.groups, group) }
      }
    }
  )

  precondition {
    condition     = !contains(flatten([for vm in var.vms : tolist(vm.groups)]), "vms")
    error_message = "The group \"vms\" is set automatically, remove it from var.vms."
  }
}
