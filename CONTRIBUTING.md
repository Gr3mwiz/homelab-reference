# Contributing

This is a public reference homelab (Proxmox VE → OpenStack → workloads, built with
OpenTofu and Ansible). It is a learning and portfolio project, not a production
environment. Issues and suggestions are welcome.

## Golden rule: no real data

This repository is public. Never put real environment data into any file, commit
message, issue or PR text. Show the *how*, not the *where*.

| Never commit | Use instead |
|---|---|
| Real IPs / subnets | RFC 5737 ranges: `192.0.2.0/24`, `198.51.100.0/24`, `203.0.113.0/24` |
| Real hostnames / domains | `pve01`, `os-aio01`, domain `lab.example` or `home.arpa` |
| Serial numbers, UUIDs, MAC addresses | omit, or `XX:XX:XX:XX:XX:XX` |
| Usernames / e-mail addresses | `admin`, `admin@lab.example` |
| Passwords, tokens, keys, Kolla `passwords.yml`, `clouds.yaml` | nothing; reference variable names only |
| OpenTofu state (`*.tfstate*`) | never committed |
| Environment-specific security details (exposed ports, VPN endpoints, concrete firewall rules, backup targets, known open vulnerabilities) | generic concepts and roles |

Anything that needs real values gets an `*.example` file
(e.g. `terraform.tfvars.example`, `inventory/hosts.yml.example`). If you are unsure
whether something is real data, ask before committing.

## Workflow

1. Branch from `main` (e.g. `feat/...`, `fix/...`, `docs/...`). No direct pushes to `main`.
2. Keep changes small and reviewable; explain *why* in the PR description.
3. Run the pre-commit hooks (gitleaks, yamllint, ansible-lint, `tofu fmt`); they must pass.
4. Open a pull request into `main`.

Conventions: English for everything; Ansible roles idempotent (a second run reports
no changes) with FQCN module names; OpenTofu variables documented with `description`
and no hard-coded values; architecture decisions as ADRs in `docs/adr/NNNN-title.md`.

## Commit messages

[Conventional Commits](https://www.conventionalcommits.org/): `feat:`, `fix:`,
`docs:`, `chore:`, `ci:`, `refactor:`, `test:`.

```
docs: add contributing and security policy
```
