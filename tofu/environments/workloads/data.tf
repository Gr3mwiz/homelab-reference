# What the administrator provides (environments/openstack), looked up by name.
data "openstack_networking_network_v2" "provider" {
  name     = "provider"
  external = true
}

data "openstack_images_image_v2" "debian_13" {
  name       = "debian-13"
  visibility = "public"
}

data "openstack_compute_flavor_v2" "this" {
  for_each = toset([for instance in var.instances : instance.flavor])

  name = each.key
}
