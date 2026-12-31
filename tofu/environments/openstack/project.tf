# The project all workloads run in, and the user that manages them. This user is
# not an administrator: it only sees and changes what belongs to the project.
resource "openstack_identity_project_v3" "workloads" {
  name        = "workloads"
  description = "Instances and networks managed by OpenTofu"
}

resource "openstack_identity_user_v3" "workloads" {
  name               = "workloads"
  description        = "Used by OpenTofu to manage the project workloads"
  default_project_id = openstack_identity_project_v3.workloads.id

  # wo = write-only: sent to OpenStack, but not stored in the state.
  password_wo         = var.project_password
  password_wo_version = var.project_password_version
}

# "member" is a standard role: create and delete things inside the project.
data "openstack_identity_role_v3" "member" {
  name = "member"
}

resource "openstack_identity_role_assignment_v3" "workloads" {
  user_id    = openstack_identity_user_v3.workloads.id
  project_id = openstack_identity_project_v3.workloads.id
  role_id    = data.openstack_identity_role_v3.member.id
}

# Without a limit, instances could use more memory than the OpenStack VM has.
resource "openstack_compute_quotaset_v2" "workloads" {
  project_id = openstack_identity_project_v3.workloads.id
  instances  = var.project_quota.instances
  cores      = var.project_quota.cores
  ram        = var.project_quota.memory_mb
}

resource "openstack_networking_quota_v2" "workloads" {
  project_id = openstack_identity_project_v3.workloads.id
  floatingip = var.project_quota.floating_ips
}
