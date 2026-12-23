# ADR-0007: OpenStack 2026.2 on Debian 13, with separate tooling

- **Status:** Accepted
- **Date:** 2026-12-23

## Context

[ADR-0003](0003-openstack-with-kolla-ansible.md) chose Kolla-Ansible, and left the release and
the guest operating system open until the start of phase 5. Checked in December 2026:

- The newest stable release is 2026.2 (October 2026), the one before is 2026.1. Both get fixes.
- 2026.2 supports Debian 13, Ubuntu 24.04 and Rocky Linux 10 as host. The container images
  should be based on the same distribution as the host.
- Kolla-Ansible 2026.2 needs `ansible-core` below 2.22 and `community.general` below 14. This
  repository uses newer versions of both.
- The Proxmox VE host has 32 GB of memory, with about 27 GB available.

## Decision

- **OpenStack 2026.2.** Starting with the newest release puts off the first upgrade.
- **Debian 13** in the VM and in the containers. The cloud image, the VM module and the `base`
  role are already in use and verified with it.
- **A separate Python environment and collections directory** for Kolla-Ansible, with their own
  pinned versions.
- **16 GB of memory** for the VM and no upgrade of the host for now. The size is one number in
  the OpenTofu configuration.

Not chosen:

- **Ubuntu 24.04 or Rocky Linux 10** – recommended by Kolla for newcomers, and with more
  tested images. Either would be a second distribution to maintain. Ubuntu is the fallback if
  Debian causes problems.
- **One environment for everything** – would mean older versions for roles that are already
  verified, and every Kolla upgrade would affect the rest of the lab.

## Consequences

- The core images (Keystone, Glance, Placement, Nova, Neutron, Horizon, MariaDB, RabbitMQ) are
  tested by Kolla on Debian. HAProxy, Keepalived, Memcached and Cinder are not, so problems
  there are more likely.
- There are two sets of Ansible versions to update.
- With 16 GB, there is room for a few small instances only.
