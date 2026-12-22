# ADR-0001: Proxmox VE as the hypervisor

- **Status:** Accepted
- **Date:** 2026-12-20 (written down 2026-12-22)

## Context

The lab runs on a single mini PC: one 6-core CPU, 32 GB RAM, one NVMe drive, one network
card. It has to carry several virtual machines at once: a router/firewall VM, monitoring,
test VMs and an OpenStack all-in-one VM that itself starts VMs (nested virtualization).

Requirements:

- Manageable as code: an API with a maintained OpenTofu provider, and an operating system
  that Ansible can configure like any other Linux host.
- Nested KVM.
- Snapshots, backups and thin-provisioned disks without extra infrastructure.
- Usable without a paid licence.

Options considered:

- **Proxmox VE** – Debian with KVM, LXC, a web UI and a REST API in one installer. Open
  source; the subscription only adds the enterprise repository and support.
- **Plain Debian with KVM/libvirt** – the smallest stack. But storage, backups, firewall
  and a remote API would have to be assembled and maintained separately, which is not
  what this project is about.
- **VMware ESXi** – common in companies, but proprietary, and it is not a general-purpose
  Linux that Ansible can manage the same way as the VMs.
- **XCP-ng** – open source, but based on Xen. OpenStack in a VM relies on nested
  virtualization, for which KVM is the more direct path.
- **OpenStack directly on the hardware** – no hypervisor layer below. But every failed
  attempt would mean reinstalling the machine, and nothing else could run next to it.

## Decision

Use **Proxmox VE** on the bare metal, installed from the official ISO.

- Everything after the installation is done by Ansible (`proxmox_host` role), not in the
  web UI. The web UI is for looking, not for configuring.
- VMs are created by OpenTofu with the `bpg/proxmox` provider.
- The `pve-no-subscription` repository is used. Its packages are tested less than those in
  the enterprise repository, which is acceptable for a lab.
- One drive, so ext4 on LVM with an LVM-thin pool for VM disks. ZFS would cost memory and
  could not offer redundancy here.

## Consequences

- An OpenStack experiment can be thrown away and rebuilt as a VM without touching the host.
- The host is Debian: SSH hardening, updates and time sync use standard Ansible modules.
- Proxmox-specific parts (firewall, API users) go through its own tools, such as `pveum`,
  and need their own idempotency checks in the role.
- Nested virtualization costs performance. For a lab this is accepted.
- A single host has no high availability: a reboot or a drive failure stops everything.
  Backups to an external target follow in phase 7.
