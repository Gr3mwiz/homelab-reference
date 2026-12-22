# ADR-0003: OpenStack with Kolla-Ansible, all-in-one in a VM

- **Status:** Accepted
- **Date:** 2026-12-20 (written down 2026-12-22)

## Context

Phase 5 builds a private cloud, phase 6 uses it like a cloud customer. The lab needs an
OpenStack deployment that

- fits on one host next to other VMs,
- can be destroyed and rebuilt from code,
- is close to how OpenStack is really operated, so that the skills carry over,
- survives a reboot.

Options considered:

- **Kolla-Ansible** – runs every OpenStack service in a container and deploys them with
  Ansible, the tool this repository already uses. It ships an all-in-one inventory, and
  the same playbooks deploy multi-node clouds.
- **DevStack** – the quickest way to a running OpenStack, but built for developers and CI.
  Its own documentation advises against production use, and it is not meant to survive a
  reboot.
- **OpenStack-Ansible** – also Ansible-based, but installs from source into LXC containers;
  more moving parts than a single-node lab needs.
- **Canonical OpenStack (Sunbeam)** – has a single-node mode, but is built on snaps, Juju
  and Kubernetes. That is a second automation stack next to Ansible.
- **Manual installation** following the OpenStack guides – the most instructive for
  understanding single services, but slow and hard to reproduce.

## Decision

Use **Kolla-Ansible** in **all-in-one** mode, inside one Proxmox VE VM created by OpenTofu.

- The VM uses the CPU type `host`, so nested KVM is available to Nova.
- It gets two network interfaces, as Kolla-Ansible requires: one for management, one for
  the provider network (floating IPs).
- Planned size: 6–8 vCPU, 16 GB RAM, 150 GB disk. Kolla-Ansible documents 8 GB RAM and
  40 GB disk as the minimum.
- The core services come first: Keystone, Glance, Placement, Nova, Neutron, Horizon.
- `globals.yml` is published as an example with placeholder values. The real file and
  `passwords.yml` live in the private repository, the latter encrypted
  ([ADR-0004](0004-secrets-management-with-sops-and-age.md)).

The guest operating system and the OpenStack release are chosen at the start of phase 5
from the Kolla-Ansible support matrix, because that list changes with every release.

## Consequences

- One automation tool from the hypervisor to the cloud.
- Rebuilding means: delete the VM, `tofu apply`, run the playbooks.
- All-in-one has no high availability, and all instances share the memory of one VM. With
  16 GB there is room for a few small instances; a RAM upgrade is decided before phase 5.
- Instances run at the second level of virtualization and are slower than on bare metal.
- Kolla-Ansible hides many details behind containers. Understanding a single service
  needs a deliberate look at its container, logs and generated configuration.
