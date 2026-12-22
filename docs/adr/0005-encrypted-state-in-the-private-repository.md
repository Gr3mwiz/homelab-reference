# ADR-0005: Encrypted OpenTofu state in the private repository

- **Status:** Accepted
- **Date:** 2026-12-22

## Context

OpenTofu records in its state which real object belongs to which block in the code.
Without the state it no longer knows the VMs it created. The state also contains
attributes of these objects in plain text, including secrets.

It therefore has to be stored safely, encrypted, and never in this public repository.
The lab has one operator, one main control node, and few changes.

Options considered:

- **Local file in the private repository** – no extra service, history and a second copy
  come with Git. No lock across machines, and the file must be committed after every change.
- **HTTP backend, such as the state registry of Gitea** – locking and versions without
  manual commits. Needs another access token, works only while the server is reachable, and
  the state exists only there unless that server is backed up.
- **S3-compatible storage** – common in companies, but one more service to run, secure and
  back up for a single small file.

## Decision

The state is a **local file in the private repository**, encrypted by **OpenTofu's own state
encryption**.

- `backend "local"` with the path from a variable without a default. A forgotten path stops
  OpenTofu instead of creating a second state somewhere else.
- AES-GCM with a key derived from a random passphrase (PBKDF2). `enforced = true` for state
  and plan files: OpenTofu refuses to write or read unencrypted data.
- The passphrase is stored with SOPS ([ADR-0004](0004-secrets-management-with-sops-and-age.md))
  in its own file. It must not share a file with the API token, because the Ansible role
  replaces that file when it rotates the token.
- `scripts/tofu-lab.sh` decrypts both secrets for one run and sets the paths.

SOPS could encrypt the state file itself, but then every run would leave it in plain text on
disk for a while. OpenTofu encrypts before it writes.

## Consequences

- No new service, and every push leaves a copy on the Git server.
- **Working rule:** `git pull` before, commit and push after every `apply`, even if nothing
  changed on the host.
- Two control nodes must not work in parallel. Diverged states cannot be merged, because the
  file is encrypted. If a second control node is used regularly, switch to a backend with
  locking; `tofu init -migrate-state` moves the state.
- Git shows that the state changed, not what changed. Use `tofu show` for the content.
- **Losing the passphrase means losing the state.** The offline backup key of ADR-0004
  covers it. As a last resort, existing objects can be brought back with `tofu import`.
- Old versions stay in the Git history, encrypted with the passphrase of their time. If the
  passphrase leaks, the secrets inside the state have to be replaced as well.
