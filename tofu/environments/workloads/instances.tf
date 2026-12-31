# All instances, one per entry in var.instances. Removing an entry deletes the
# instance together with its disk.
locals {
  username = "ansible"

  # Read by cloud-init on first boot. The user is the same as on the other VMs,
  # so the Ansible roles fit without changes.
  #
  # The image contains no package lists. "ansible-playbook --check" does not
  # download any, so without package_update it would fail on a new instance.
  user_data = <<-EOT
    #cloud-config
    ${yamlencode({
  package_update = true
  users = [{
    name                = local.username
    shell               = "/bin/bash"
    sudo                = "ALL=(ALL) NOPASSWD:ALL"
    lock_passwd         = true
    ssh_authorized_keys = var.ssh_public_keys
  }]
})}
  EOT
}

# Network card of the instance.
resource "openstack_networking_port_v2" "this" {
  for_each = var.instances

  name               = each.key
  network_id         = openstack_networking_network_v2.workloads.id
  security_group_ids = [openstack_networking_secgroup_v2.base.id]

  fixed_ip {
    subnet_id = openstack_networking_subnet_v2.workloads.id
  }
}

resource "openstack_compute_instance_v2" "this" {
  for_each = var.instances

  name      = each.key
  image_id  = data.openstack_images_image_v2.debian_13.id
  flavor_id = data.openstack_compute_flavor_v2.this[each.value.flavor].id
  user_data = local.user_data

  network {
    port = openstack_networking_port_v2.this[each.key].id
  }

  # Without the router, the first boot has no internet and no metadata.
  depends_on = [openstack_networking_router_interface_v2.workloads]

  lifecycle {
    # Both only matter on first boot. A new image or key must not replace
    # instances that are in use.
    ignore_changes = [image_id, user_data]
  }
}

# Address in the provider network. OpenStack translates it to the internal one.
resource "openstack_networking_floatingip_v2" "this" {
  for_each = var.instances

  description = each.key
  pool        = data.openstack_networking_network_v2.provider.name
  port_id     = openstack_networking_port_v2.this[each.key].id

  # Only possible once the router connects both networks.
  depends_on = [openstack_networking_router_interface_v2.workloads]
}
