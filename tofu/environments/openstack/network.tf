# Network with the floating IPs. "flat" means without VLAN, and "physnet1" is the
# name Kolla-Ansible gives to the second network card of the VM.
resource "openstack_networking_network_v2" "provider" {
  name     = "provider"
  external = true
  # Projects can take floating IPs from it, but cannot connect instances directly.
  shared = false

  segments {
    network_type     = "flat"
    physical_network = "physnet1"
  }
}

resource "openstack_networking_subnet_v2" "provider" {
  name       = "provider"
  network_id = openstack_networking_network_v2.provider.id
  cidr       = var.provider_network.cidr
  gateway_ip = var.provider_network.gateway
  # Only routers and floating IPs use this subnet, and they do not ask for DHCP.
  enable_dhcp = false

  allocation_pool {
    start = var.provider_network.first_ip
    end   = var.provider_network.last_ip
  }
}
