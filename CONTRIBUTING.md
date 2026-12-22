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
3. Run the pre-commit hooks (see [Quality checks](#quality-checks)); they must pass.
4. Open a pull request into `main`.

Conventions: English for everything; Ansible roles idempotent (a second run reports
no changes) with FQCN module names; OpenTofu variables documented with `description`
and no hard-coded values; architecture decisions as ADRs in `docs/adr/NNNN-title.md`.

## Quality checks

Install the pre-commit hooks once after cloning (tool versions come from `uv.lock`
and `.mise.toml`):

```sh
uv sync
uv run ansible-galaxy collection install -r ansible/requirements.yml -p ansible/collections
uv run pre-commit install
uv run pre-commit run --all-files   # optional: check the whole tree
```

The hooks run gitleaks, yamllint, ansible-lint, `tofu fmt` and a real-data check
(`scripts/check-real-data.sh`). The real-data check always rejects IPv4 addresses
outside the documentation ranges and MAC addresses.

**`.real-data-patterns`** is an optional, local-only file for your own real values
(hostnames, domains, usernames, subnets). It is gitignored and must never be
committed. Put one extended regex per line; blank lines and `#` comments are
ignored. Matches are reported as `file:line` only, so the real value never ends
up in logs.

**Escape hatch:** a line containing `real-data: allow` is skipped by the generic
IP and MAC checks, e.g. a four-part version number that looks like an IPv4 address.
It does not bypass `.real-data-patterns`. Use it sparingly.

## Commit messages

[Conventional Commits](https://www.conventionalcommits.org/): `feat:`, `fix:`,
`docs:`, `chore:`, `ci:`, `refactor:`, `test:`.

```
docs: add contributing and security policy
```
