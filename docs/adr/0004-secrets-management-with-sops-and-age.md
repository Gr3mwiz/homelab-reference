# ADR-0004: Secrets management with SOPS and age

- **Status:** Accepted
- **Date:** 2026-12-20

## Context

Secrets are needed across several tools and phases:

- **Ansible** (phase 1+): e.g. the Proxmox API token for OpenTofu, created by the
  `proxmox_host` role.
- **OpenTofu** (phase 2+): Proxmox API credentials, later OpenStack credentials.
- **Kolla-Ansible** (phase 5): `passwords.yml`, `clouds.yaml`.
- Possibly **Kubernetes** (phase 6, optional).

They live encrypted in the private repository ([ADR-0002](0002-two-repository-model.md)).
The public repository holds no secrets, so CI needs no keys.

Options considered:

- **Ansible Vault** – built into ansible-core, no extra tools, native support in
  Kolla-Ansible. But it covers Ansible only, encrypts whole files (diffs are opaque) and
  relies on one shared password that must be distributed to every machine.
- **SOPS with age** – encrypts the *values* of YAML/JSON files and leaves keys readable;
  works with Ansible (`community.sops`), OpenTofu (a SOPS provider) and any other tool
  via `sops exec-file`/`exec-env`; uses one age key pair per device with any number of
  recipients.
- **A secrets server** (e.g. HashiCorp Vault/OpenBao) – powerful, but another service to
  run, secure and back up; out of proportion for a single-host lab.

## Decision

Use **SOPS with age** for all secrets in the private repository.

- **Keys:** one age key pair per control node (e.g. a laptop and a second machine), plus
  one **offline backup key** kept outside any device. All are recipients of every file.
  Private keys never enter a repository; the default location is
  `~/.config/sops/age/keys.txt`.
- **Configuration:** `.sops.yaml` in the private repository maps paths to recipients.
  Encrypted files are named `*.sops.yaml` so they are recognisable at a glance.
- **Ansible:** `community.sops` loads encrypted `group_vars`/`host_vars` through its vars
  plugin, so playbooks reference plain variable names.
- **OpenTofu:** secrets are read from SOPS files (provider or `sops exec-env`), never
  written to `*.tfvars` in plain text. Protecting the state itself is decided separately
  in phase 2.
- **Kolla-Ansible:** `passwords.yml` is stored SOPS-encrypted and decrypted only for the
  duration of a run (`scripts/kolla-lab.sh`; `sops exec-file` does not work, because
  Kolla-Ansible only reads the file from its configuration directory).
- **Tooling:** `sops` and `age` are pinned in `.mise.toml`, `community.sops` in
  `ansible/requirements.yml`.

## Consequences

- One method and one kind of key for every tool; adding a tool later does not add a
  second secrets mechanism.
- Diffs of encrypted files show *which* values changed, which keeps reviews meaningful.
- Adding or removing a device is `sops updatekeys`, without sharing a password.
- **Removing a recipient does not protect old ciphertext:** earlier versions stay in Git
  history and remain decryptable with the removed key. If a key may be compromised,
  rotate the affected secrets themselves, not just the recipients.
- **Losing all private keys means losing the secrets** – hence the offline backup key.
- Two extra tools and a short learning curve (`.sops.yaml` rules, `sops` editing).
- Kolla-Ansible needs an extra decrypt step that Ansible Vault would not need; this is
  accepted for the sake of a single method.
