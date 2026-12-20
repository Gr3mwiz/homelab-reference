# ADR-0002: Two-repository model

- **Status:** Accepted
- **Date:** 2026-12-20

## Context

The lab is built entirely as code and published as a reference. Running it, however,
needs real values: IP addresses, hostnames, API tokens, passwords, OpenTofu variables,
Kolla-Ansible's `passwords.yml`. None of these may appear in a public repository –
not even encrypted, because the layout and metadata of real environments are themselves
sensitive, and encrypted files in a public history can never be fully withdrawn.

Keeping a single private repository would hide the work. Keeping a single public
repository with values stripped by hand is error-prone.

## Decision

The project is split into two repositories:

1. **Public repository** (this one, on GitHub): all code, roles, modules, documentation
   and ADRs. Anything that needs real values ships as an `*.example` file with
   placeholder values (RFC 5737 addresses, `lab.example`). It must be usable as a
   reference on its own.
2. **Private repository** (on a self-hosted Git server, outside the lab): includes the
   public repository as a **Git submodule** and adds only environment-specific data –
   real inventories, variable files and encrypted secrets
   (see [ADR-0004](0004-secrets-management-with-sops-and-age.md)).

Rules:

- Code changes are made in the public repository; the private repository only pins a
  submodule commit and holds data.
- No real data flows from private to public. Safeguards: `.gitignore`, pre-commit hooks
  (gitleaks and a real-data check against documentation ranges and private patterns)
  and the same checks in CI.
- The public repository describes only the reference lab, never any other environment.

## Consequences

- The public repository stays clean by construction, not by manual review alone.
- The private repository can be lost without losing any code; it only needs a backup of
  its data and keys.
- Updating means two steps: merge in public, then bump the submodule in private. This
  also makes the deployed version explicit and easy to roll back.
- Contributors and readers cannot run the lab without supplying their own values –
  intended, since the `*.example` files document exactly what is needed.
