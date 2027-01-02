# Ansible

Configuration management for the reference lab. Ansible configures what OpenTofu
provisions, starting with the Proxmox VE host itself. For the whole path from an empty disk
to a configured host, see the [runbook](../docs/runbooks/fresh-install.md).

```
ansible/
├── ansible.cfg              # repository-wide settings (paths, SSH, output)
├── requirements.yml         # pinned collections
├── inventory/
│   ├── hosts.yml.example    # placeholder inventory (real inventory is never committed)
│   └── group_vars/
│       ├── all.yml.example     # placeholder variables (automation user, SSH keys)
│       ├── backup_servers.yml.example  # placeholder variables (firewall, token, e-mail)
│       ├── router.yml.example  # placeholder variables (networks, DNS servers)
│       └── vms.yml.example     # placeholder variables (who may log in to the VMs)
├── playbooks/
│   ├── ping.yml             # connectivity check, changes nothing
│   ├── bootstrap.yml        # one-time setup of the automation user
│   └── site.yml             # main playbook: hosts, router VM, all VMs, monitoring VM, OpenStack VM, backup server
├── roles/
│   ├── backup_server/       # Proxmox Backup Server, outside the lab host
│   ├── base/                # what every VM has in common: SSH, updates, time
│   ├── grafana/             # monitoring VM: dashboard for the metrics
│   ├── node_exporter/       # metrics of a VM for Prometheus
│   ├── openstack_host/      # what the OpenStack VM needs before Kolla-Ansible
│   ├── prometheus/          # monitoring VM: collects the metrics
│   ├── proxmox_host/        # Proxmox VE host configuration
│   └── router/              # router VM: firewall, NAT, DNS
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
ANSIBLE_INVENTORY = "{{config_root}}/inventory"
```

`ANSIBLE_CONFIG` is needed because Ansible only finds `ansible.cfg` on its own in the
current directory. Relative paths in `ansible.cfg` (roles, collections) are resolved
relative to the file, so they keep pointing into this repository. `ANSIBLE_INVENTORY`
overrides the default inventory. Ansible then runs from the submodule's pinned tooling:

```sh
uv run --project public ansible-playbook public/ansible/playbooks/ping.yml
```

`ANSIBLE_INVENTORY` names the directory, not a file, so Ansible reads every inventory in it
and merges them:

| File | Content | Written by |
|---|---|---|
| `hosts.yml` | the Proxmox VE hosts and the backup server | hand |
| `vms.json` | the VMs, with address, user, groups and jump host | `scripts/tofu-lab.sh`, after every `apply` and `destroy` |
| `instances.json` | the instances in OpenStack, in the same form | `scripts/tofu-openstack.sh`, after every `apply` and `destroy` of `workloads` |
| `group_vars/` | variables per group | hand |

Never edit the two JSON files: the next `apply` overwrites them. Change the VM in `tofu/lab.tfvars`
or the instance in `tofu/workloads.tfvars` instead. They are committed together with the state. Ansible could also ask OpenTofu on every
run, but then each playbook would have to decrypt the state first. To see the result:

```sh
uv run --project public ansible-inventory --graph
```

**A playbook reaches everything it names.** `site.yml` configures the Proxmox VE hosts, the
router, the backup server and all VMs, including the instances in OpenStack. Use
`--limit proxmox_hosts`, `--limit vms`, `--limit instances` or the name of a VM for a part.
Some tags exist in several roles, so `--tags updates` without `--limit` also updates the host.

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
| `network` | internal bridges from `proxmox_host_internal_bridges`, see below |
| `storage` | allow cloud images and snippets on `proxmox_host_image_storage`, install the cloud-init file for all VMs |
| `api_user` | user, role and token for OpenTofu, see [API access](#api-access-for-opentofu) |
| `notifications` | e-mail notifications, only if `proxmox_host_smtp_server` is set, see [Notifications](#notifications) |
| `backup` | nightly backups of the VMs in `proxmox_host_backup_vms`, see [Backups](#backups) |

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

**Internal bridges.** The role adds the bridges of the [network plan](../docs/network.md) that
are missing. It never changes or removes an existing one, and stops if a configured bridge has
a network card or an address. Applying the change reloads the network of the host, so keep the
local console within reach. The role first checks that nothing but the new bridges would
change. A timer then restores the previous configuration after three minutes unless a new SSH
login works. To delete a bridge, remove it from the variable and then in the web UI.

## Router

The `router` role turns `rt01` into the router of the [network plan](../docs/network.md). It is
the second part of `site.yml`.

| Tag | What it does |
|---|---|
| `firewall` | nftables rules, NAT, IPv4 forwarding |
| `dns` | dnsmasq as DNS forwarder for the lab and the provider network |

**Inventory.** The VM comes from OpenTofu, see [Inventory](#inventory). Set the variables in
`group_vars/router.yml`, see `inventory/group_vars/router.yml.example`. Without `--limit`, the
Proxmox VE hosts are configured too:

```sh
uv run --project public ansible-playbook public/ansible/playbooks/site.yml --limit router --check
```

Repeat it without `--check` to apply the changes. `bootstrap.yml` leaves VMs out, because
cloud-init has already created the automation user.

**Protection against locking yourself out.** The role stops if the control node is not in
`router_management_networks`, or if a network is on the wrong network card. New rules are
checked first and loaded in one step. A timer on the router restores the previous rules after
three minutes unless a new SSH login works. Only then are they saved for the next boot. If a run
fails at "Log in again through the firewall", wait three minutes, fix the rules and run it again.

**Order.** Forwarding is switched on after the rules are active, never before.

**Provider network.** Optional. With `router_provider_network`, the router also serves the network
of the OpenStack floating IPs on its third card. To add the card to an existing router, put it in
`tofu/lab.tfvars` and [rebuild the VM](../docs/runbooks/rebuild-router.md): cloud-init only sets up
network cards on the first boot.

Useful commands on the router:

```sh
sudo nft list ruleset          # active rules; the counter shows rejected lab traffic
sudo journalctl -u dnsmasq     # DNS forwarder
```

To start over with a new VM, see the [runbook](../docs/runbooks/rebuild-router.md).

Status: verified on Debian 13 in December 2026, second run `changed=0`. The
[network plan](../docs/network.md#how-the-separation-was-checked) lists the checks from a lab VM.
The rollback was only tested in containers, it has never been needed on the real router.

## All VMs

The `base` role is the third part of `site.yml` and runs on every VM, including the router.
Cloud-init sets up a VM once, on its first boot; this role is responsible from then on.

| Tag | What it does |
|---|---|
| `users` | SSH keys and sudo of the automation user |
| `ssh` | SSH hardening: keys only, no root login, no X11 |
| `firewall` | nftables rules for incoming traffic, not on the router |
| `time` | time zone (`base_timezone`), systemd-timesyncd |
| `updates` | full upgrade, daily security updates, check for a pending kernel reboot |

```sh
uv run --project public ansible-playbook public/ansible/playbooks/site.yml --limit vms --check
uv run --project public ansible-playbook public/ansible/playbooks/site.yml --limit vms
```

**SSH keys.** The list is `bootstrap_authorized_keys`, the same as for the Proxmox VE hosts. The
file on the VM is replaced as a whole. A timer on the VM restores the previous keys after three
minutes unless a new SSH login works, because no user on a VM has a password. If a run fails at
"Log in again with the new keys", wait three minutes, fix the list and run it again.

New VMs get their first keys from `tofu/lab.tfvars`, so change them there too. OpenTofu then
updates existing VMs in place. Expect cloud-init to run again on their next boot, which gives
them a new SSH host key; compare it as in the [runbook](../docs/runbooks/rebuild-router.md) and
run this role again.

**Firewall.** The router separates the lab from the outside, but traffic between two lab VMs
never passes through it. So every VM closes everything except ping and SSH from
`base_ssh_networks`. Set that variable in `group_vars/vms.yml`, see
`inventory/group_vars/vms.yml.example`; it is the address of the router in the lab network,
because the router is the jump host. Outgoing traffic is not filtered.

Open the ports of a service in the `group_vars` of its group:

```yaml
base_firewall_rules:
  - { protocol: tcp, port: 9100, from: ["198.51.100.30"] }
```

If a VM is in several groups that set this list, only one of them counts, because Ansible does
not merge lists. The role only manages its own table, so rules of other software such as Docker
stay as they are. A container port published by Docker does not pass through these rules.
Protection against locking yourself out works as on the [router](#router).

**Instances in OpenStack** are the group `instances` inside the group `vms`, so this role applies to
them without changes. Only `base_ssh_networks` differs, because they see the router with its address
in the provider network. It comes from `ssh_networks` in `tofu/workloads.tfvars`, which also feeds
the security group. Both firewalls therefore allow SSH from the same place. A port for a service
has to be opened in both.

**Daily updates.** `unattended-upgrades` installs security updates and the updates of Debian
point releases every day, so a VM is not left behind when no playbook runs for weeks. It never
reboots.

**Reboots.** The role only reports a pending reboot. Allow it for one VM at a time:

```sh
uv run --project public ansible-playbook public/ansible/playbooks/site.yml \
  --limit test01 --tags updates -e base_reboot_allowed=true
```

A reboot of the router cuts off all VMs behind it until it is back.

Status: verified on Debian 13 in December 2026, on the router and on two lab VMs, second run
`changed=0`. The firewall was checked from one lab VM to the other: SSH was open before the role
and blocked after it, also after a reboot. Both rollbacks were only tested in containers, they
have never been needed on a real VM.

## Monitoring

Prometheus on `mon01` fetches CPU, memory, disk and network values from every VM. The reasons for
a VM of its own are in [ADR-0009](../docs/adr/0009-monitoring-in-its-own-vm.md).

| Role | Runs on | What it does |
|---|---|---|
| `node_exporter` | all VMs | offers the metrics on port 9100 |
| `prometheus` | group `monitoring` | queries all VMs every 30 seconds, keeps the values for 30 days |
| `grafana` | group `monitoring` | shows the values on one page |

Each role has one tag, its name. Three settings belong together:

- `groups = ["monitoring"]` for the VM in `tofu/lab.tfvars`
- `base_firewall_rules` in `group_vars/vms.yml`: opens port 9100 of every VM for `mon01`
- `router_metrics_clients` and `prometheus_target_address` in `group_vars/router.yml`: the same for
  the router, which has its own firewall and is reached at its lab address

A new VM is monitored after the next run for the VM itself and for `mon01`.

**Instances in OpenStack** are queried at their floating IP. Three firewalls are on the way, and each
one allows port 9100 for `mon01` only: the router (`router_metrics_clients`), the security group
(`metrics_networks` in `tofu/workloads.tfvars`) and the instance itself (`base_firewall_rules`).

```sh
uv run --project public ansible-playbook public/ansible/playbooks/site.yml --limit mon01
uv run --project public ansible-playbook public/ansible/playbooks/site.yml \
  --limit rt01,os-aio01 --tags firewall,node_exporter
```

**Is everything up?** `1` means that the last query worked, `0` that it failed:

```sh
uv run --project public ansible mon01 -m ansible.builtin.command \
  -a "promtool query instant http://localhost:9090 up"
```

**Password of Grafana.** Required. Create the encrypted file and enter the variable below, with at
least 12 characters:

```sh
sops inventory/group_vars/monitoring.sops.yaml
```

```yaml
grafana_admin_password: a-long-random-password
```

To change it, change the file and run the role again. A password changed in the web interface is set
back on the next run.

**Web interfaces.** Both only listen on `mon01` itself. Open a tunnel, then <http://localhost:3000>
for Grafana (user `admin`) or <http://localhost:9090> for Prometheus, which has no login:

```sh
ssh -N -L 3000:localhost:3000 -L 9090:localhost:9090 -J ansible@192.0.2.2 ansible@198.51.100.30
```

**Dashboard.** `roles/grafana/files/vms.json` is the only copy, so changes cannot be saved in the web
interface. To change it, edit a copy there, export it as JSON and replace the file. The colors of the VMs
are fixed in it by name. A VM that is not listed gets a color from Grafana, which may repeat one.

**Package source.** Debian has no Grafana package. It comes from the repository of the manufacturer,
with three limits: the role checks the fingerprint of the signing key, `apt` takes nothing but
`grafana` from there, and only within the major version `grafana_major_version`. The daily updates
include it. Of the plugins Grafana normally downloads at startup, only the one for Prometheus is
allowed.

Status: all three roles are verified on Debian 13 in December 2026, second run `changed=0`. Neither
another lab VM nor an instance could read the metrics of others. Tested only in a
container with a stand-in for Grafana: a wrong signing key, a changed password, and the daily update.

## OpenStack VM

The `openstack_host` role is the last part of `site.yml` and runs on the VMs in the group
`openstack`. It prepares the VM; installing OpenStack is the job of Kolla-Ansible.

| Tag | What it does |
|---|---|
| `network` | switch on the card for the provider network, without an address |
| `hosts` | make the name of the VM stand for its lab address, also after a reboot |

```sh
uv run --project public ansible-playbook public/ansible/playbooks/site.yml --limit os-aio01
```

**Provider card.** OpenStack takes over the second network card and needs it switched on, without
an address. Proxmox VE leaves such a card out of the cloud-init data, so after the first boot it
is off and keeps its system name, `ens19`, instead of `eth1`. The role stops if the card in
`openstack_host_provider_interface` has an address, because then it is the wrong one.

**Name of the VM.** RabbitMQ does not start if the name of the VM stands for `127.0.1.1`. Cloud-init
writes exactly that to `/etc/hosts` at every boot, because Proxmox VE asks for it. The role changes
the template cloud-init uses.

## Backup server

The `backup_server` role turns a Debian server outside the lab host into the target for the backups.
The reasons are in [ADR-0010](../docs/adr/0010-backups-outside-the-lab-host.md). The server gets the
[`base` role](#all-vms) first. All tasks of this role have the tag `backup_server`.

**Before the first run.** Create the server by hand: Debian 13, the automation user with your SSH key
and sudo, and a second, empty disk for the backups. Add it to the group `backup_servers` in
`hosts.yml` and copy `inventory/group_vars/backup_servers.yml.example`. `bootstrap.yml` leaves the
server out.

```sh
uv run --project public ansible-playbook public/ansible/playbooks/site.yml --limit backup_servers --check
uv run --project public ansible-playbook public/ansible/playbooks/site.yml --limit backup_servers
```

**Disk.** The role formats `backup_server_disk` only if it is empty. It stops if the disk has
partitions, another file system or is mounted elsewhere. After a rebuild of the server, backups
already on the disk are used again.

**Access.** The Proxmox VE host logs in with a token that may add backups and read them, but not
delete them. The role encrypts the token on the control node, as for
[OpenTofu](#api-access-for-opentofu), in the file `backup_server_token_file`. To replace it, add
`-e backup_server_token_rotate=true`. Port 8007 is open for the Proxmox VE host only
(`base_firewall_rules`). After replacing the token, run the tag `backup` for the Proxmox VE host.

**Jobs.** Backups start at 22:00, see [Backups](#backups). The server does the rest:

| When | What |
|---|---|
| daily, 23:30 | remove old backups: 7 daily, 4 weekly and 3 monthly ones stay |
| daily, 04:00 | free the space they used (garbage collection) |
| Sunday, 05:00 | read the backups and compare checksums |

Days without a backup do not count, so the last seven stay even if the lab is off for a month.

**E-mails.** Only for warnings and errors. Set the server and the user name in
`group_vars/backup_servers.yml` and the password in an encrypted file:

```sh
sops inventory/group_vars/backup_servers.sops.yaml
```

```yaml
backup_server_smtp_password: another-app-password
```

After every change the role sends a test e-mail and restores the old settings if that fails. No
e-mail is sent when a backup is missing, because the server does not know that one was due.

**Updates.** The daily updates include the packages of Proxmox. The kernel stays the one of Debian.

Useful commands on the server:

```sh
sudo proxmox-backup-manager task list --all true        # what ran, and the result
sudo proxmox-backup-manager garbage-collection status lab
sudo proxmox-backup-manager verify-job run lab          # check new backups now
```

Status: tested with Proxmox Backup Server 4.2 in a Debian 13 container in January 2027; the second
run changed nothing in this role. Checked there as well: a backup and its restore, deleting with the
token (refused), a damaged backup (e-mail), a missing disk (backup refused) and a rebuild with the
old disk.

## Backups

The `proxmox_host` role backs up the VMs in `proxmox_host_backup_vms` every night at 22:00, if the
list is not empty. Only list what cannot be built again from this repository. The
[backup server](#backup-server) has to be set up first, because its role creates the token.

```sh
uv run --project public ansible-playbook public/ansible/playbooks/site.yml --limit proxmox_hosts --tags backup
```

**Encryption.** The host encrypts every backup before it is sent. The first run creates the key and
stores it with SOPS in `proxmox_host_backup_key_file`. **Commit this file and copy it off both
machines: without the key, no backup can be read.** The role never replaces a key. It stops if the
host uses another one than the file.

**While the VM runs.** The VM is not stopped. The guest agent pauses its file systems for a moment, so
a restored VM starts as if it had lost power. Databases have to cope with that, which is why a restore
has to be tested.

**Host switched off.** If the host was off at 22:00, the backup runs after the next start. That does
not work the other way round: if only the backup server was off, the backup fails and the next one
runs on the following day.

**E-mails.** With [Notifications](#notifications), the host reports every backup, also the successful
ones. If no e-mail arrives for days although the host was on, something is wrong.

Useful commands on the host:

```sh
sudo pvesm list pbs                # all backups
sudo pvesh create /nodes/$(hostname)/vzdump --vmid 101 --storage pbs --mode snapshot   # back up now
```

Status: tested with Proxmox VE 9.3 and Proxmox Backup Server 4.2 in containers in January 2027, second
run `changed=0`. Checked there: two scheduled backups of a small running VM, a restore with the same
checksum, no restore without the key, a restore with the key from SOPS, a server that is off (e-mail),
a missed run and a replaced token. The guest agent was not part of that test.

## Notifications

With `proxmox_host_smtp_server` set, Proxmox VE sends all notifications by e-mail: failed
backups, available updates, and mails from local services such as SMART warnings. The host
only connects outwards to the mail provider; nothing has to be opened to the internet.

Server and user name go into the normal inventory (see
`inventory/group_vars/all.yml.example`). The password goes into an encrypted file next to
it, which Ansible decrypts in memory:

```sh
sops inventory/group_vars/proxmox_hosts.sops.yaml
```

```yaml
proxmox_host_smtp_password: the-app-password
```

Use an app password that is valid for this host only, if the provider offers it. It can be
revoked without touching the account. On the host, Proxmox VE stores it in plain text in
`/etc/pve/priv/notifications.cfg`, readable by root only.

After every change the role sends a test e-mail. If that fails, it restores the previous
settings. The role replaces the whole notification configuration, so targets and matchers
added in the web UI are removed on the next run.

To test the path of a SMART warning, send a mail to root on the host:

```sh
printf 'Subject: test\n\nMail to root\n' | sudo sendmail root
```

One limit: Proxmox VE does not retry. A notification sent while the internet connection is
down is lost.

## Idempotency check

Running `site.yml` on a host that is already configured must change nothing. To verify
this after changing the role, run the full playbook twice, without `--tags`:

```sh
cd ansible
uv run ansible-playbook playbooks/site.yml   # may report changes
uv run ansible-playbook playbooks/site.yml   # must report changed=0 and failed=0
```

The first run applies whatever is new, including package updates. The second run is the
check. If it reports `changed`, the task name in the output shows which part is not
idempotent. The one legitimate exception is a package update published between the runs.

Two limits to keep in mind:

- Tasks that run plain commands (`pveum`, `systemd-run`, ...) cannot detect changes on
  their own. The role reads the current state first and runs the command only if needed,
  so `skipping` in the second run is the expected result there.
- The check proves that nothing changes, not that the settings are right. That is the job
  of the checks inside the role, such as `sshd -T` or the login through the firewall.

Status: verified on Proxmox VE 9.3 in December 2026, `changed=0`.

There is no Molecule scenario. The role depends on parts that a container does not have
(the `/etc/pve` cluster file system, the Proxmox VE firewall, KVM), so a test there would
mostly exercise stand-ins.

## API access for OpenTofu

OpenTofu talks to the Proxmox VE API with its own user (`opentofu@pve`), a custom role
and an API token. The user has no password; the token is the only way in. It has the
same permissions as the user (`privsep=0`), because the user exists for this token only.

Run this part from the private repository, with `sops` in the `PATH` and
`proxmox_host_api_token_file` set in the inventory:

```sh
uv run --project public ansible-playbook public/ansible/playbooks/site.yml --tags api_user
```

**Secret.** Proxmox VE shows the token secret only once. The role encrypts it with SOPS on
the control node straight away (see [ADR-0004](../docs/adr/0004-secrets-management-with-sops-and-age.md))
and then logs in with it once. If encryption fails, the token is deleted again. The file
holds one key, `PROXMOX_VE_API_TOKEN`, the variable the `bpg/proxmox` provider reads:

```sh
public/scripts/tofu-lab.sh plan   # decrypts the token for this run, see tofu/README.md
```

**Rotation.** The token has no expiry date. To replace it, for example after a suspected
leak, run the command above with `-e proxmox_host_api_token_rotate=true` and commit the
changed file. The old token stops working immediately.

**Paths.** The role is granted on `/vms`, `/nodes`, the host's bridges
(`/sdn/zones/localnetwork`) and the two default storages, not on `/`. Permissions the user
has beyond `proxmox_host_api_paths` are revoked on the next run.

| Privilege | Needed to |
|---|---|
| `VM.Allocate` | create and delete VMs |
| `VM.Audit` | read VM configuration and state |
| `VM.Clone` | create VMs from a template |
| `VM.Config.CDROM`, `.CPU`, `.Cloudinit`, `.Disk`, `.HWType`, `.Memory`, `.Network`, `.Options` | set the matching part of the VM configuration |
| `VM.GuestAgent.Audit` | read a VM's IP addresses from its guest agent |
| `VM.PowerMgmt` | start and stop VMs |
| `Datastore.Audit` | list storages and their content |
| `Datastore.AllocateSpace` | create VM disks |
| `Datastore.AllocateTemplate` | add cloud images and ISOs |
| `Datastore.Allocate` | delete them again (`tofu destroy`) |
| `Sys.AccessNetwork` | let the host download an image from a URL |
| `Sys.Audit` | read node status |
| `SDN.Use` | connect VMs to bridges |

Left out on purpose: `Permissions.Modify` and `User.Modify` (could grant itself more
rights), `Sys.Modify` (host and network configuration), `Sys.Console` (shell on the host)
and `VM.GuestAgent.Unrestricted` (run commands inside VMs). If OpenTofu reports a missing
privilege later, add it to `proxmox_host_api_privileges` with a reason in this table.
