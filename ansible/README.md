# Ansible

Configuration management for the reference lab. Ansible configures what OpenTofu
provisions, starting with the Proxmox VE host itself.

```
ansible/
├── ansible.cfg              # repository-wide settings (paths, SSH, output)
├── requirements.yml         # pinned collections
├── inventory/
│   └── hosts.yml.example    # placeholder inventory (real inventory is never committed)
├── playbooks/               # entry points, e.g. ping.yml
├── roles/                   # roles, e.g. proxmox_host (Phase 1)
└── collections/             # installed collections (gitignored)
```

## Setup

From the repository root (tool versions come from `uv.lock`):

```sh
uv sync
uv run ansible-galaxy collection install -r ansible/requirements.yml -p ansible/collections
```

## Inventory

Real inventories are never committed. Everything below `inventory/` is gitignored
except `*.example` files. There are two ways to supply one:

**Public clone.** Copy the example and fill in your own values. `ansible.cfg` uses
`inventory/hosts.yml` by default.

```sh
cp ansible/inventory/hosts.yml.example ansible/inventory/hosts.yml
```

**Private companion repository** (see [ADR-0002](../docs/adr/0002-two-repository-model.md)).
The real inventory lives there, next to this repository as a submodule. Two environment
variables connect them, for example in the private repository's `.mise.toml`:

```toml
[env]
ANSIBLE_CONFIG = "{{config_root}}/public/ansible/ansible.cfg"
ANSIBLE_INVENTORY = "{{config_root}}/inventory/hosts.yml"
```

`ANSIBLE_CONFIG` is needed because Ansible only finds `ansible.cfg` on its own in the
current directory. Relative paths in `ansible.cfg` (roles, collections) are resolved
relative to the file, so they keep pointing into this repository. `ANSIBLE_INVENTORY`
overrides the default inventory. Ansible then runs from the submodule's pinned tooling:

```sh
uv run --project public ansible-playbook public/ansible/playbooks/ping.yml
```

## First connection

Host key checking stays on. Before the first connection to a new host, compare its
SSH host key fingerprint with the one shown on the host's console, for example:

```sh
# on the host (console or web shell)
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
# on the control node, after connecting once with plain ssh
ssh-keygen -lF 192.0.2.10
```

Accept the key only if both match. Do not disable host key checking to get past this.

## Smoke test

```sh
cd ansible
uv run ansible-playbook playbooks/ping.yml
```

`ping.yml` changes nothing; it only checks SSH access and the Python interpreter on
every host. Until the bootstrap playbook has created the automation user, add
`-e ansible_user=root`.
