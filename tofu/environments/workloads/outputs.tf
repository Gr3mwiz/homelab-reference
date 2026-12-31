output "instance_addresses" {
  description = "Floating IP of each instance. Log in through the router VM: ssh -J ansible@<rt01> ansible@<floating IP>."
  value       = { for name, floating_ip in openstack_networking_floatingip_v2.this : name => floating_ip.address }
}
