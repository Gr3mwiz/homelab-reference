# Sizes an instance can have. Only an administrator can create them.
locals {
  flavors = {
    "lab.small"  = { vcpus = 1, memory_mb = 1024, disk_gb = 10 }
    "lab.medium" = { vcpus = 2, memory_mb = 2048, disk_gb = 20 }
  }
}

resource "openstack_compute_flavor_v2" "this" {
  for_each = local.flavors

  name      = each.key
  vcpus     = each.value.vcpus
  ram       = each.value.memory_mb
  disk      = each.value.disk_gb
  is_public = true
}
