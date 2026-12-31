terraform {
  # The exact OpenTofu version is pinned in .mise.toml.
  required_version = "~> 1.13"

  required_providers {
    openstack = {
      source = "terraform-provider-openstack/openstack"
      # The exact version is in .terraform.lock.hcl.
      version = "~> 3.6"
    }
  }
}
