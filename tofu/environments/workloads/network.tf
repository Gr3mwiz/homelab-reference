# Network of the project. Nothing outside knows it: the router hides it behind
# its own address (NAT) and leads to the provider network.
resource "openstack_networking_network_v2" "workloads" {
  name = "workloads"
}

resource "openstack_networking_subnet_v2" "workloads" {
  name            = "workloads"
  network_id      = openstack_networking_network_v2.workloads.id
  cidr            = var.network_cidr
  dns_nameservers = var.dns_servers
}

resource "openstack_networking_router_v2" "workloads" {
  name                = "workloads"
  external_network_id = data.openstack_networking_network_v2.provider.id
}

# Connects the router with the network of the project.
resource "openstack_networking_router_interface_v2" "workloads" {
  router_id = openstack_networking_router_v2.workloads.id
  subnet_id = openstack_networking_subnet_v2.workloads.id
}
