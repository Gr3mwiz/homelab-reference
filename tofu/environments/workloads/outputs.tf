output "instance_addresses" {
  description = "Floating IP of each instance. Log in through the router VM: ssh -J ansible@<rt01> ansible@<floating IP>."
  value       = { for name, floating_ip in openstack_networking_floatingip_v2.this : name => floating_ip.address }
}

# Read by Ansible as inventory/instances.json, see tofu/README.md. The group is
# part of "vms", so the instances get the same baseline as the VMs of the lab.
output "ansible_inventory" {
  description = "The instances as an Ansible inventory: group \"instances\", inside the group \"vms\"."
  value = {
    vms = {
      children = { instances = {} }
    }
    instances = {
      hosts = {
        for name, floating_ip in openstack_networking_floatingip_v2.this : name => {
          ansible_host = floating_ip.address
          ansible_user = local.username
          # Ansible fills in the router from vms.json, which knows its address.
          ansible_ssh_common_args = "-o ProxyJump={{ hostvars[groups['router'][0]].ansible_user }}@{{ hostvars[groups['router'][0]].ansible_host }}"
          # Firewall inside the instance: the same networks as in the security group.
          base_ssh_networks = var.ssh_networks
        }
      }
    }
  }
}
