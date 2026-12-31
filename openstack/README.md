# OpenStack

OpenStack 2026.2 runs in one VM, installed by Kolla-Ansible: every service is a container on
that VM. Reasons: [ADR-0003](../docs/adr/0003-openstack-with-kolla-ansible.md) (method) and
[ADR-0007](../docs/adr/0007-openstack-release-and-guest-system.md) (release, guest system).

```
pyproject.toml, uv.lock   pinned Kolla-Ansible and OpenStack client, apart from the main environment
requirements.yml          pinned Ansible collections for it
ansible.cfg               Ansible settings, used for Kolla-Ansible only
globals.yml.example       settings of the installation, with example addresses
```

Kolla-Ansible runs on the control node and reaches the VM over SSH, through the router.

## What it needs

| What | Where it comes from |
|---|---|
| VM with two network cards | [`tofu/`](../tofu/README.md), prepared by the roles `base` and `openstack_host` |
| Settings | `openstack/globals.yml` in the private repository, copied from `globals.yml.example` |
| Passwords | `secrets/kolla-passwords.sops.yaml` in the private repository, encrypted, see below |
| How to reach the VM | `inventory/vms.json` in the private repository, written by `scripts/tofu-lab.sh` |

`scripts/kolla-lab.sh` collects all of this for a single run.

## Setup

Run everything from the root of the private repository, which contains this one as `public/`.
Once per clone, and after changes to `requirements.yml`:

```sh
public/scripts/kolla-lab.sh install-deps
```

Once per installation:

```sh
mkdir -p openstack
cp public/openstack/globals.yml.example openstack/globals.yml   # then fill in the real values
public/scripts/kolla-lab.sh genpwd
```

`genpwd` creates a random password for every service and stores all of them encrypted. It refuses
to run a second time, because new passwords would not fit a running OpenStack.

## Usage

```sh
public/scripts/kolla-lab.sh bootstrap-servers   # install Docker on the VM
public/scripts/kolla-lab.sh prechecks           # only checks, changes nothing
public/scripts/kolla-lab.sh pull                # download the container images
public/scripts/kolla-lab.sh deploy              # configure and start all services
```

Everything after the script name is passed on to `kolla-ansible`.

**Passwords.** Kolla-Ansible reads them from an unencrypted file in its configuration directory
only; the option `--passwords` of release 23.0.0 checks another file but does not use it. So the
script decrypts them into a directory in memory, which only the current user can read, and deletes
it at the end, also after an error or Ctrl+C. On the VM, Kolla-Ansible stores the passwords in
plain text in `/etc/kolla`, readable by root only.

**Inventory.** Kolla-Ansible sorts its services into many groups. The script takes them from the
`all-in-one` example of the installed release and puts the VM there in place of `localhost`. After
an update they still match the release.

**Images.** The ready-made images on quay.io are meant for testing. Kolla-Ansible only uses them
if `kolla_test_images` is set, which is a deliberate choice for this lab.

**One address for all APIs.** HAProxy accepts the requests at `kolla_internal_vip_address` and
passes them on, Keepalived sets the address on the VM. One VM could do without both, but Kolla
does not recommend or test that, and larger installations work the same way.

## Command line

```sh
public/scripts/openstack-lab.sh service list
```

`scripts/openstack-lab.sh` passes everything on to the client `openstack`, as user `admin`. The
firewall of the VM only lets SSH in, so the script opens an SSH connection through the router and
sends the requests through it (SOCKS proxy). No API port has to be opened.

Projects, networks, images and flavors are managed by OpenTofu, see
[`tofu/README.md`](../tofu/README.md#openstack). Use the client to look at them. With
`--os-cloud workloads` it logs in as the user of that project instead of `admin`.

The login data is built in memory for each run, from `globals.yml` and the encrypted passwords.
`kolla-ansible post-deploy` would write it to files instead, which is why it is not used here.

## Reboot of the VM

The containers start by themselves; wait a few minutes until all are healthy. Instances stay off
until they are started again: `scripts/tofu-openstack.sh workloads apply` starts all of them.

| Symptom after a reboot | Look at |
|---|---|
| The APIs do not answer | `ip -br address show eth0` on the VM must list `kolla_internal_vip_address` too. If not: is `sysctl net.ipv4.ip_nonlocal_bind` 1? |
| Nova and Neutron are unhealthy, the APIs answer | RabbitMQ: `getent ahostsv4 os-aio01` on the VM must not say `127.0.1.1` |

A container gets its copy of `/etc/hosts` when it starts. After a change to that file on the VM,
running containers still use the old one. If `deploy` then fails at "Ensure RabbitMQ users exist",
run `systemctl restart kolla-kolla_toolbox-container` on the VM and repeat it.

## Update

Kolla-Ansible, `ansible-core` and the collections belong together. For a new release, compare
`requirements.yml` with `requirements.yml` and `requirements-core.yml` of Kolla-Ansible, which
are in `openstack/.venv/share/kolla-ansible/`.

Status: deployed on Debian 13 in December 2026, all containers healthy, also after a reboot of the
VM.
