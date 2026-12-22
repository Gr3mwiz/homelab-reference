output "proxmox_version" {
  description = "Version of Proxmox VE reported by the API."
  value       = data.proxmox_version.this.version
}

output "vm_addresses" {
  description = "IPv4 address of each VM, reported by its guest agent."
  value       = { for name, vm in module.vm : name => vm.ipv4_address }
}

# Ansible reads JSON as an inventory, so this output can be used directly:
# see tofu/README.md.
output "ansible_inventory" {
  description = "The VMs as an Ansible inventory: all of them in the group \"vms\", plus the groups set in var.vms."
  value = merge(
    {
      vms = {
        hosts = {
          for name, vm in module.vm : name => {
            # A fixed address is known in advance, a DHCP address comes from the guest agent.
            ansible_host = var.vms[name].ipv4_address == "dhcp" ? vm.ipv4_address : split("/", var.vms[name].ipv4_address)[0]
            ansible_user = vm.username
          }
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
