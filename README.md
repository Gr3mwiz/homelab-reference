# homelab-reference

A public **reference homelab**, built entirely as code:

```
Proxmox VE  →  OpenStack (Kolla-Ansible, all-in-one)  →  workloads
```

Provisioning is done with **OpenTofu**, configuration with **Ansible**.
The goal is learning and a portfolio: every piece should be small, reviewable and
explainable.

> **This is a lab, not a production environment.** Defaults favour clarity over
> resilience. Do not copy it into production without your own review.

## Status

Phase 4 (baseline configuration) is complete and released as `v0.5.0`: OpenTofu writes the
Ansible inventory after every `apply`, and one playbook run gives a new VM hardened SSH, daily
security updates and its own firewall. That firewall also blocks traffic between VMs in the lab,
which the router never sees. Next up: Phase 5 – OpenStack in a single VM with Kolla-Ansible.
See the [roadmap](docs/roadmap.md) for the phases, and the
[milestones](https://github.com/Gr3mwiz/homelab-reference/milestones) for open work.

## Repository layout

```
docs/            ADRs, runbooks, network plan, roadmap
tofu/            modules/ and environments/
ansible/         roles/, playbooks/, inventory examples
openstack/       Kolla-Ansible: pinned tooling and example settings
scripts/         helper scripts (read-only diagnostics etc.)
.github/         CI workflows
```

## Principles

- **Everything as code.** No manual, undocumented changes.
- **Idempotent.** A second Ansible run reports no changes.
- **Pinned tooling.** Tool versions are pinned in the repo, not taken from the host.
- **Decisions are recorded** as ADRs in `docs/adr/`.
- **Show the *how*, not the *where*.** Generic hardening is documented openly;
  environment-specific details are not.

## No real data in this repository

This repository is public and contains only placeholders: documentation-reserved IP
ranges (RFC 5737), example hostnames and `*.example` files.
Real values (addresses, hostnames, credentials, state) live in a separate private
repository that includes this one as a Git submodule.

To use it yourself, copy each `*.example` file, fill in your own values and keep the
result out of version control.

## Tooling

Versions are pinned so that the same tools run on a laptop and in CI.

Prerequisite: [mise](https://mise.jdx.dev/), activated in your shell
(`mise activate`, see the [docs](https://mise.jdx.dev/getting-started.html)), then run `mise trust` once in the repo.


```bash
mise install    # OpenTofu, uv, gitleaks (.mise.toml)
uv sync         # ansible-core, ansible-lint, yamllint, pre-commit (pyproject.toml + uv.lock)
uv run ansible-galaxy collection install -r ansible/requirements.yml -p ansible/collections
```

All Python-based tools run via `uv run` (for example `uv run ansible-lint`), so the
pinned versions in `.venv` are used instead of anything installed system-wide.

## Getting started

Follow the runbook [Fresh install to ready host](docs/runbooks/fresh-install.md): from an
empty disk to a Proxmox VE host configured by Ansible. Details on inventory, playbooks and
the `proxmox_host` role are in [`ansible/README.md`](ansible/README.md).

Then create VMs with OpenTofu: connection to the host, encrypted state, cloud image and the
VM module are described in [`tofu/README.md`](tofu/README.md). The first VM is the router: see
the [network plan](docs/network.md) and the [`router` role](ansible/README.md#router). Every VM
then gets the [`base` role](ansible/README.md#all-vms).

OpenStack is work in progress, see [`openstack/README.md`](openstack/README.md).

## How this was built

This project is built with AI assistance. [Claude](https://claude.com/claude-code)
works as a pair programmer: it proposes changes, explains the reasoning and writes
drafts. The maintainer reviews every change, runs everything themselves and must be
able to explain every line.

Working agreements for the AI assistant are kept in [`CLAUDE.md`](CLAUDE.md), and
changes go through feature branches and pull requests, with pre-commit checks as
quality gates.

## License

[MIT](LICENSE)
