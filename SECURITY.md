# Security Policy

## Scope

This repository is a **reference homelab** for learning and portfolio purposes. It is
**not a production environment**, and no real credentials or environment data are
stored here (see [CONTRIBUTING.md](CONTRIBUTING.md)).

In scope:

- Insecure patterns or misconfigurations in the code (OpenTofu, Ansible, scripts, CI)
- Accidentally committed secrets or real environment data
- Weak hardening guidance in the docs

Out of scope: the maintainer's private environment, and issues in upstream tools
(Proxmox VE, OpenStack, Kolla-Ansible, etc.), which should be reported to those projects.

## Reporting a vulnerability

Please use GitHub's **private vulnerability reporting**: go to the repository's
**Security** tab and choose **Report a vulnerability**. Do not open a public issue
for security problems.

If you find leaked secrets or real data, report it the same way so it can be removed
and rotated before it is discussed publicly.

This is a hobby project, so responses are best-effort.
