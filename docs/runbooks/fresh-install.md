# Runbook: fresh install to ready host

From an empty disk to a Proxmox VE host that is fully configured by Ansible. Also the way
back after a failed drive or a broken host.

All values are placeholders: host `pve01.lab.example`, address `192.0.2.10/24`, gateway
and DNS server `192.0.2.1`.

> **What has been tested.** Steps 5 to 8 were run on the lab host. Steps 1 to 4 describe
> the original installation, partly from memory and completed from the official
> [installation guide](https://pve.proxmox.com/pve-docs/chapter-pve-installation.html).
> The whole runbook has not yet been repeated in one go on an empty disk, and the notes
> on reinstalling are untested.

> **Warning.** The installation erases the selected drive. When reinstalling, copy backups
> and anything else you need to another machine first.

## Before you start

- A USB stick larger than the ISO image; its content is erased
- Monitor and keyboard on the host, only needed until step 4
- Control node with this repository and its tools, see the [README](../../README.md#tooling)
- Your own inventory and SOPS setup, see [`ansible/README.md`](../../ansible/README.md#inventory)
- A free IP address **outside** the DHCP range of your router, or reserved there for the host

## 1. Create the USB stick

Download the ISO and its SHA256 checksum from
[proxmox.com](https://www.proxmox.com/en/downloads), then compare the two:

```sh
sha256sum proxmox-ve_*.iso
```

Find the stick with `lsblk`, once before and once after plugging it in. The new entry is
the stick. It must not be mounted. Then write the image:

```sh
sudo dd bs=1M conv=fdatasync if=./proxmox-ve_9.x-x.iso of=/dev/sdX
```

`/dev/sdX` stands for the whole stick, not a partition like `/dev/sdX1`. A wrong name here
overwrites another disk, so check it twice.

## 2. Check the firmware settings

Open the firmware setup (BIOS/UEFI) of the host:

| Setting | Value | Why |
|---|---|---|
| Intel VT-x / AMD-V | enabled | required for KVM |
| Intel VT-d / AMD-Vi | enabled | only for passing hardware through to VMs |
| Boot order | USB first | starts the installer |

If you know the key for the one-time boot menu, use that and leave the boot order alone.
On the lab host only the boot order had to be changed; virtualization was already enabled.

Secure Boot can stay enabled with an installer of Proxmox VE 8.1 or newer.

## 3. Install

Boot from the stick and choose **Install Proxmox VE (Graphical)**.

| Page | Value |
|---|---|
| Target disk | the internal drive; keep the default file system **ext4** |
| Location | country, time zone, keyboard layout |
| Password, e-mail | a strong, unique root password; `admin@lab.example` |
| Management interface | the wired network card |
| Hostname (FQDN) | `pve01.lab.example` |
| IP address (CIDR) | `192.0.2.10/24` |
| Gateway, DNS server | `192.0.2.1` |

**The network page is easy to get wrong.** The installer fills it with values it received
via DHCP. They look like a dynamic setup, but are written to the host as a **fixed**
address. The router does not know that and may give the same address to another device
later. So enter an address outside the DHCP range, or reserve the address in the router.

With ext4, the installer creates the volume group `pve` with `root`, `swap` and the thin
pool `data`. They appear in Proxmox VE as the storages `local` (ISOs, images) and
`local-lvm` (VM disks).

Check the summary, start the installation and remove the stick before the reboot. If you
changed the boot order in step 2, set the internal drive first again.

## 4. Check the result

- The console shows a login prompt and the address of the web UI.
- `https://192.0.2.10:8006` opens. The certificate warning is expected, because the host
  uses its own certificate authority. Log in as `root`, realm **Linux PAM**.
- In the shell of the web UI (node → Shell):

  ```sh
  pveversion
  grep -Ec '(vmx|svm)' /proc/cpuinfo   # more than 0: VT-x or AMD-V is active
  ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
  ```

Keep the fingerprint from the last command for the next step.

## 5. First SSH connection

From here on, everything happens on the control node. After a **re**installation, remove
the host key of the old system first:

```sh
ssh-keygen -R 192.0.2.10
```

Copy your public key to root. SSH shows the fingerprint of the host; answer `yes` only if
it matches the one from step 4.

```sh
ssh-copy-id -i ~/.ssh/id_ed25519_homelab.pub root@192.0.2.10
```

Then check that Ansible reaches the host:

```sh
cd ansible
uv run ansible-playbook playbooks/ping.yml -e ansible_user=root
```

With a private companion repository, run the playbooks from there instead, see
[`ansible/README.md`](../../ansible/README.md#inventory). After a reinstallation, its inventory
still lists the old VMs. Add `--limit proxmox_hosts` to every playbook until they exist again.

## 6. Bootstrap

Creates the automation user and switches to the no-subscription package repository:

```sh
uv run ansible-playbook playbooks/bootstrap.yml
uv run ansible-playbook playbooks/ping.yml
```

The second command connects as the automation user. If it works, root is no longer needed.

## 7. Configure the host

Set these variables in the inventory first:

- `proxmox_host_management_networks`: must contain the control node
- `proxmox_host_api_token_file`: where the encrypted API token is stored
- optional, for notifications by e-mail: `proxmox_host_smtp_server`, see
  [`ansible/README.md`](../../ansible/README.md#notifications)

```sh
uv run ansible-playbook playbooks/site.yml --check
uv run ansible-playbook playbooks/site.yml
```

On a fresh host, `--check` can stop at a task that depends on an earlier change, because
check mode does not make that change. Read the message; it is not necessarily a fault.

The second command installs all updates, hardens SSH, enables the firewall and creates the
API token. If it reports a pending reboot, let Ansible do it:

```sh
uv run ansible-playbook playbooks/site.yml --tags updates -e proxmox_host_reboot_allowed=true
```

Finally, commit the new `*.sops.yaml` file in the private repository. After a
reinstallation it replaces the old one, whose token no longer exists.

## 8. Verify

```sh
uv run ansible-playbook playbooks/site.yml   # must report changed=0 and failed=0
```

- `ssh -o PubkeyAuthentication=no root@192.0.2.10` is refused with
  `Permission denied (publickey)`.
- `sudo pve-firewall status` on the host reports `enabled/running`.
- The web UI still opens.

The host is ready. Create VMs with OpenTofu next, see [`tofu/README.md`](../../tofu/README.md).

## If something goes wrong

| Symptom | Way out |
|---|---|
| Host does not boot from the stick | check the boot order; write the stick again and compare the checksum |
| Graphical installer shows no picture | choose **Install Proxmox VE (Terminal UI)** |
| Web UI not reachable | on the console: `ip -br addr` and `cat /etc/network/interfaces` |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | expected after a reinstallation, see step 5; otherwise find out why before you connect |
| SSH login no longer possible | local console as root, remove `/etc/ssh/sshd_config.d/10-hardening.conf`, then `systemctl reload ssh` |
| Locked out by the firewall | local console as root: `pve-firewall stop` |
