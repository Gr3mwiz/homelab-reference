# CLAUDE.md – homelab-reference

Instructions for Claude Code when working in this repository.

## Project

Public **reference homelab**: Proxmox VE → OpenStack (Kolla-Ansible, all-in-one) → workloads,
built entirely as code with **OpenTofu** (provisioning) and **Ansible** (configuration).
Purpose: learning and portfolio. This is a lab, **not a production environment**.

The maintainer runs everything himself and must be able to explain every line.
Explain *why* when introducing something new; prefer small, reviewable changes.

## Golden rule: no real data

This repository is **public**. Never write real environment data into any tracked file,
commit message, issue or PR text.

| Never commit | Use instead |
|---|---|
| Real IPs / subnets | RFC 5737 ranges: `192.0.2.0/24`, `198.51.100.0/24`, `203.0.113.0/24` |
| Real hostnames / domains | `pve01`, `os-aio01`, domain `lab.example` or `home.arpa` |
| Serial numbers, UUIDs, MAC addresses | omit or `XX:XX:XX:XX:XX:XX` |
| Usernames / e-mail addresses | `admin`, `admin@lab.example` |
| Passwords, tokens, keys, Kolla `passwords.yml`, `clouds.yaml` | nothing – reference variable names; real values live in the private repo, encrypted |
| OpenTofu state (`*.tfstate*`) | never committed |
| Environment-specific security details (exposed ports, VPN endpoints, concrete firewall rules, backup targets, known open vulnerabilities) | generic concepts and roles |

Principle: **show the *how*, not the *where*.** Generic hardening is documented openly.

If you see real data in command output (e.g. from SSH sessions), do not copy it into files.
When unsure whether something is real data: ask first.

Real values are provided by a separate private repository that includes this one as a
Git submodule. Provide `*.example` files (e.g. `terraform.tfvars.example`,
`inventory/hosts.yml.example`) for everything that needs real values.

## Conventions

- **Language:** English for all files, comments, commit messages and docs.
- **Commits:** Conventional Commits (`feat:`, `fix:`, `docs:`, `chore:`, `ci:`, `refactor:`, `test:`).
- **Workflow:** feature branches + pull requests into `main`; no direct pushes to `main`.
- **Decisions:** architecture decisions as ADRs in `docs/adr/NNNN-title.md`.
- **Tool versions:** pinned in the repo (`.mise.toml`, `pyproject.toml` + `uv.lock`,
  `ansible/requirements.yml`). Do not rely on system-wide installs.
- **Ansible:** roles are idempotent; a second run must report no changes. FQCN module names.
- **OpenTofu:** `tofu fmt` clean, variables documented with `description`, no hard-coded values.
- **Quality gates:** pre-commit (gitleaks, yamllint, ansible-lint, tofu fmt) must pass before commit.

## Layout (target)

```
docs/            ADRs, runbooks, network plan, roadmap
tofu/            modules/ and environments/
ansible/         roles/, playbooks/, inventory examples
openstack/       Kolla-Ansible: pinned tooling and example settings
scripts/         helper scripts (read-only diagnostics etc.)
.github/         CI workflows
```

## AI assistance

This project is built with AI assistance (Claude) as a pair programmer. This is stated
openly in the README ("How this was built").
