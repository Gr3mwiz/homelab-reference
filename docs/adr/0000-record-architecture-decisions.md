# ADR-0000: Record architecture decisions

- **Status:** Accepted
- **Date:** 2026-12-20

## Context

This repository is built step by step over several phases (see the [roadmap](../roadmap.md)).
Many choices – tools, repository layout, security trade-offs – are made early and shape
everything that follows. Without a record, the *why* behind them gets lost, and later
changes risk undoing a decision without knowing what it protected against.

The project is also a portfolio: readers should be able to follow the reasoning, not just
the result.

## Decision

Architecturally significant decisions are recorded as **Architecture Decision Records**
(ADRs), following Michael Nygard's lightweight format.

- One Markdown file per decision in `docs/adr/`, named `NNNN-short-title.md`.
- Numbers are assigned in order and never reused. Gaps are allowed when a number is
  reserved for a decision planned in a later phase.
- Each ADR has the sections **Context**, **Decision**, **Consequences**, plus status and date.
- Status is one of `Proposed`, `Accepted`, `Superseded by ADR-NNNN` or `Deprecated`.
- Accepted ADRs are not rewritten. A changed decision gets a new ADR that supersedes the
  old one; the old ADR only gets its status updated.
- ADRs are written in English, contain no real environment data (see
  [CONTRIBUTING.md](../../CONTRIBUTING.md)) and are added through pull requests like any
  other change.

## Consequences

- Decisions and their trade-offs are visible and reviewable in one place.
- Writing an ADR costs a few minutes per decision; small, easily reversible choices do
  not need one.
- The index below is kept up to date in the same pull request that adds an ADR.

## Index

| ADR | Title | Status |
|---|---|---|
| [0000](0000-record-architecture-decisions.md) | Record architecture decisions | Accepted |
| [0001](0001-proxmox-ve-as-hypervisor.md) | Proxmox VE as the hypervisor | Accepted |
| [0002](0002-two-repository-model.md) | Two-repository model | Accepted |
| [0003](0003-openstack-with-kolla-ansible.md) | OpenStack with Kolla-Ansible, all-in-one in a VM | Accepted |
| [0004](0004-secrets-management-with-sops-and-age.md) | Secrets management with SOPS and age | Accepted |
| [0005](0005-encrypted-state-in-the-private-repository.md) | Encrypted OpenTofu state in the private repository | Accepted |
| [0006](0006-router-vm-with-debian-and-nftables.md) | Router VM with Debian and nftables | Accepted |
| [0007](0007-openstack-release-and-guest-system.md) | OpenStack 2026.2 on Debian 13, with separate tooling | Accepted |
| [0008](0008-separate-opentofu-environments-for-openstack.md) | Separate OpenTofu environments for OpenStack | Accepted |
| [0009](0009-monitoring-in-its-own-vm.md) | Monitoring in its own VM | Accepted |
| [0010](0010-backups-outside-the-lab-host.md) | Backups on a server outside the lab host | Accepted |
