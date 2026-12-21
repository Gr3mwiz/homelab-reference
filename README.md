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

Phase 0 (foundation: repository rules, quality gates, secrets tooling) is complete and
released as `v0.1.0`. Next up: Phase 1 – Proxmox from scratch. Nothing is deployable yet.
See the [roadmap](docs/roadmap.md) for the phases, and the
[milestones](https://github.com/Gr3mwiz/homelab-reference/milestones) for open work.

## Repository layout

```
docs/            ADRs, runbooks, network plan, roadmap
tofu/            modules/ and environments/
ansible/         roles/, playbooks/, inventory examples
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

Not yet available. Prerequisites and a quickstart will be added once the first
modules and roles exist.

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
