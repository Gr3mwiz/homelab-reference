# Login as the user of the project "workloads", not as administrator.
# scripts/tofu-openstack.sh writes a clouds.yaml in memory for each run and
# names the entry to use (see tofu/README.md).
provider "openstack" {}
