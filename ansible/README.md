# Ansible

Configuration management for the reference lab. Ansible configures what OpenTofu
provisions, starting with the Proxmox VE host itself.

```
ansible/
├── ansible.cfg              # repository-wide settings (paths, SSH, output)
├── requirements.yml         # pinned collections
├── inventory/
│   ├── hosts.yml.example    # placeholder inventory (real inventory is never committed)
│   └── group_vars/
│       └── all.yml.example  # placeholder variables (automation user, SSH keys)
├── playbooks/
│   ├── ping.yml             # connectivity check, changes nothing
│   ├── bootstrap.yml        # one-time setup of the automation user
│   └── site.yml             # main playbook: full host configuration
├── roles/
│   └── proxmox_host/        # Proxmox VE host configuration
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

## Bootstrap

A fresh host only has `root`. `bootstrap.yml` connects as root once and creates the
automation user that all later playbooks use:

1. **Package repositories** (Proxmox VE hosts only, via the `proxmox_host` role):
   adds the `pve-no-subscription` repository and disables the enterprise
   repositories with `Enabled: false`. Without a subscription they return
   `401 Unauthorized`, and `apt` cannot install anything.
2. **Automation user**: installs `sudo`, creates the user (no password, SSH key login
   only), writes `authorized_keys` from the inventory (the file is replaced as a
   whole, so only listed keys can log in) and adds a validated sudoers drop-in.
3. **Verification**: logs in again as the new user and checks that `sudo` leads to
   root.

Set the variables next to your inventory (see `inventory/group_vars/all.yml.example`):
`bootstrap_user` (must match `ansible_user`) and `bootstrap_authorized_keys`. The
playbook stops before changing anything if no key is set.

```sh
cd ansible
uv run ansible-playbook playbooks/bootstrap.yml        # root login by SSH key
uv run ansible-playbook playbooks/bootstrap.yml -k     # root login by password (needs sshpass)
```

A second run reports no changes. From then on, playbooks run without
`-e ansible_user=root`. Root login over SSH is restricted to keys by the SSH
hardening in `site.yml`, so `-k` no longer works after that.

Repository notes: only deb822 `.sources` files are handled, as written by the
Proxmox VE 9 installer. If you already added a no-subscription repository under a
different file name, remove it to avoid duplicate sources. A Ceph no-subscription
repository is added only if `proxmox_host_ceph_release` is set (e.g. `squid`).

## Host configuration

After the bootstrap, `site.yml` is the playbook for everything else. It connects as
the automation user and applies the `proxmox_host` role:

```sh
cd ansible
uv run ansible-playbook playbooks/site.yml
```

| Tag | What it does |
|---|---|
| `repositories` | package repositories, see [Bootstrap](#bootstrap) |
| `packages` | base packages from `proxmox_host_packages` |
| `updates` | full upgrade (`dist`), then a check for a pending kernel reboot |
| `time` | time zone (`proxmox_host_timezone`), chrony |
| `locale` | system locale (`proxmox_host_locale`) |
| `ssh` | SSH hardening: key-based login only, see below |
| `virtualization` | nested virtualization; IOMMU only if `proxmox_host_iommu_enabled` is set |
| `smart` | drive health monitoring (smartd) |
| `firewall` | Proxmox VE firewall, see below |

Use `--tags` or `--skip-tags` to run only a part, e.g. `--skip-tags updates` to change
the configuration without installing updates.

**Reboots.** A new kernel needs a reboot, which stops all VMs on the host. By default
the role only reports it. To let Ansible reboot the host and wait until it is back:

```sh
uv run ansible-playbook playbooks/site.yml --tags updates -e proxmox_host_reboot_allowed=true
```

The host reboots only if a newer kernel is installed than the one running. Do not use
this while an older kernel is pinned (`proxmox-boot-tool kernel pin`): the host would
reboot on every run.

**SSH hardening.** The role turns off password login over SSH and limits root to keys.
It stops before changing anything if the automation user has no authorized key,
validates the new settings before they are used, and logs in again afterwards to prove
that access still works. The web UI and the local console are not affected and still
accept passwords; use them if SSH access is ever lost.

**Firewall.** Incoming traffic is dropped, except from
`proxmox_host_management_networks` to the management ports; set that variable in your
inventory. The role refuses to start if the control node is outside these networks.
While activating new rules, a timer on the host restores the previous configuration
after three minutes unless a new SSH login and the web UI port work. Changes made in
the web UI under Datacenter → Firewall are overwritten by the next run.
