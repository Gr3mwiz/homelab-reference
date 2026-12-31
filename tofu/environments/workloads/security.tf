# A security group is a firewall outside the instance, applied by OpenStack to
# its network card. Incoming traffic is blocked unless a rule allows it. OpenStack
# adds rules for outgoing traffic itself: all allowed. Where it may go from
# there is decided by the router VM, see docs/network.md.
resource "openstack_networking_secgroup_v2" "base" {
  name        = "base"
  description = "SSH and ping from the jump host, for every instance"
}

resource "openstack_networking_secgroup_rule_v2" "ssh" {
  for_each = toset(var.ssh_networks)

  security_group_id = openstack_networking_secgroup_v2.base.id
  description       = "SSH from the jump host"
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 22
  port_range_max    = 22
  remote_ip_prefix  = each.key
}

resource "openstack_networking_secgroup_rule_v2" "ping" {
  for_each = toset(var.ssh_networks)

  security_group_id = openstack_networking_secgroup_v2.base.id
  description       = "Ping from the jump host"
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "icmp"
  remote_ip_prefix  = each.key
}

# The metrics have no login, so only the monitoring VM may read them. The router
# VM must let it through as well, see router_metrics_clients in Ansible.
resource "openstack_networking_secgroup_rule_v2" "metrics" {
  for_each = toset(var.metrics_networks)

  security_group_id = openstack_networking_secgroup_v2.base.id
  description       = "Metrics (Node Exporter) for the monitoring VM"
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 9100
  port_range_max    = 9100
  remote_ip_prefix  = each.key
}
