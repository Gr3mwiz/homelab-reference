# Roadmap

This roadmap tracks the build-out of the reference homelab, phase by phase.
Each completed phase is tagged as a release.

Status: `[ ]` open · `[~]` in progress · `[x]` done · `[-]` dropped

This file is the overview. Open work is tracked as
[issues](https://github.com/Gr3mwiz/homelab-reference/issues), grouped by
[milestones](https://github.com/Gr3mwiz/homelab-reference/milestones) (one per phase).
They are created from this roadmap by `scripts/bootstrap-github-issues.sh`.

## Architecture at a glance

```
Layer 3  Workloads        instances/networks in OpenStack  ← OpenTofu (openstack provider) + Ansible
Layer 2  Private cloud    OpenStack (Kolla-Ansible, AIO)    ← Ansible
Layer 1  Virtualization   Proxmox VMs and networks          ← OpenTofu (bpg/proxmox) + Ansible
Layer 0  Hardware         single mini PC, Proxmox VE 9
```

## Ground rules

- **No real data** in this repository – see [CONTRIBUTING.md](../CONTRIBUTING.md).
  Real values live in a private companion repository that includes this one as a submodule.
- **Show the *how*, not the *where*:** generic hardening is documented openly;
  environment-specific details stay private.
- This is a **reference lab**, separate from any production environment.
  No credentials, keys or tokens are shared between them.

---

## Phase 0 – Foundation · `v0.1.0` · released
- [x] Public repository created, commit e-mail privacy enabled
- [x] Tooling on the control node: git, uv, mise, pre-commit, gitleaks
- [x] `CLAUDE.md` with data rules and conventions
- [x] Base structure: folders, README (incl. "How this was built"), MIT license, `.gitignore`, `.editorconfig`
- [x] Roadmap in the repository (this file)
- [x] `CONTRIBUTING.md` (data rules, placeholder values) and `SECURITY.md` (scope: reference lab)
- [x] Pinned tool versions: `.mise.toml` (OpenTofu), `pyproject.toml` + `uv.lock` (ansible-core, ansible-lint), `ansible/requirements.yml`
- [x] Pre-commit hooks: gitleaks, yamllint, ansible-lint, `tofu fmt`, plus a local check against real-data patterns
- [x] CI (GitHub Actions) running the same checks on push and pull request
- [x] Secrets tooling decided (SOPS + age, ADR-0004); ADR-0000 "Record architecture decisions", ADR-0002 "Two-repository model"
- [x] Branch protection on `main`, Conventional Commits, first pull request merged
- [x] GitHub issues and milestones (one milestone per phase)
- [x] Private companion repository wired up (submodule, encrypted secrets)

## Phase 1 – Proxmox from scratch · `v0.2.0` · released
- [x] Docs: BIOS settings (VT-x, VT-d) and ISO installation with placeholder values
- [x] Ansible skeleton: `ansible.cfg`, inventory example
- [x] Bootstrap playbook: automation user, SSH key, sudo
- [x] Role `proxmox_host`: package repositories (no-subscription, deb822), updates, base packages
- [x] Role `proxmox_host`: time/NTP, locale, SSH hardening
- [x] Role `proxmox_host`: nested virtualization, optional IOMMU
- [x] Role `proxmox_host`: Proxmox firewall, notifications, SMART monitoring
- [x] Role `proxmox_host`: least-privilege API user, role and token for OpenTofu
- [x] Idempotency proof (second run = no changes); no Molecule, see `ansible/README.md`
- [x] ADR-0001 Proxmox, ADR-0003 OpenStack deployment method; runbook ["Fresh install to ready host"](runbooks/fresh-install.md)

## Phase 2 – OpenTofu: VMs as code · `v0.3.0` · released
- [x] Provider configuration `bpg/proxmox`, variables, `*.tfvars.example`; see [`tofu/README.md`](../tofu/README.md)
- [x] State strategy: [ADR-0005](adr/0005-encrypted-state-in-the-private-repository.md)
- [x] Cloud image and cloud-init file for all VMs (image reference instead of a template VM)
- [x] Module `modules/vm` and a first test VM
- [x] Outputs for the Ansible inventory

## Phase 3 – Networking · `v0.4.0` · released
- [x] [Network plan](network.md) with documentation IP ranges (diagram), [ADR-0006](adr/0006-router-vm-with-debian-and-nftables.md)
- [x] Role `proxmox_host`: internal bridges (lab network, OpenStack provider network)
- [x] Router/firewall VM (Debian and nftables), role `router`, tests from a lab VM; runbook ["Rebuild the router VM"](runbooks/rebuild-router.md)

## Phase 4 – Ansible: baseline configuration · `v0.5.0` · released
- [x] Inventory generated from OpenTofu outputs: `scripts/tofu-lab.sh` writes it after every `apply`
- [x] Role `base`: users, SSH, updates, firewall, time
- [-] Molecule tests: moved to the backlog, the role is checked on real VMs instead, see [`ansible/README.md`](../ansible/README.md#all-vms)

## Phase 5 – OpenStack · `v0.6.0` · released
- [x] Resource check: start with 32 GB, no RAM upgrade for now
- [x] Guest OS and Kolla-Ansible release: [ADR-0007](adr/0007-openstack-release-and-guest-system.md)
- [x] All-in-one VM via OpenTofu (host CPU type, two NICs)
- [x] Kolla-Ansible: `globals.yml.example` public, real values and passwords private, see [`openstack/README.md`](../openstack/README.md)
- [x] Deployment, smoke test (image, network, instance, floating IP) and reboot test

## Phase 6 – Workloads on OpenStack · `v0.7.0` · released
- [x] OpenTofu `openstack` provider: project, networks, security groups, instances
  - [x] As administrator: project, user, limits, provider network, image, flavors; [ADR-0008](adr/0008-separate-opentofu-environments-for-openstack.md)
  - [x] As user of the project: network, router, security group, instances; see [`tofu/README.md`](../tofu/README.md#instances)
- [x] Ansible configuration of instances: in the inventory automatically, same `base` role as the VMs
- [x] Monitoring (Prometheus, Grafana, Node Exporter)
  - [x] Prometheus in its own VM, Node Exporter on the lab VMs; [ADR-0009](adr/0009-monitoring-in-its-own-vm.md)
  - [x] Instances in OpenStack
  - [x] Grafana with a dashboard as code
- [ ] k3s, planned for `v0.9.0`

## Phase 7 – Backup & recovery · `v0.8.0`
- [~] VM backups to an external target: by hand for now, a schedule follows
  - [x] Backup server outside the lab host; [ADR-0010](adr/0010-backups-outside-the-lab-host.md)
  - [ ] Scheduled, encrypted backups of the OpenStack VM
- [x] Restore test of the OpenStack VM; runbook ["Back up and restore the lab"](runbooks/backup-and-restore.md)

## Phase 8 – Portfolio polish · `v1.0.0`
- [ ] README: architecture diagram, quickstart, sanitized screenshots
- [ ] Documentation site (MkDocs on GitHub Pages)
- [ ] Renovate, badges, changelog

## Ideas / backlog
- Unattended Proxmox VE installation (`answer.toml.example`); moved out of phase 1, saves little with a single host
- Molecule scenario for the `base` role in CI; moved out of phase 4
- Secure AI in operations: self-hosted LLM in an isolated lab network, access control, secrets handling for AI agents
- Reusable AI-assistant configurations for IaC repositories (e.g. `CLAUDE.md` template, review skills)
- Write-up: "Building a homelab with an AI pair programmer"
