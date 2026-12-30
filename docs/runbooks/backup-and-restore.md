# Runbook: back up and restore the lab

Save what cannot be created again from this repository, and prove that the copy works. The
target is an external disk that is only connected during a backup.

| What | Backup | Why |
|---|---|---|
| Private repository: values, encrypted secrets, OpenTofu state | Git bundle, part 1 | Without it, nothing here can be rebuilt as it was |
| age key | Offline backup key, see [ADR-0004](../adr/0004-secrets-management-with-sops-and-age.md) | Without it, the secrets stay encrypted |
| `os-aio01` | `vzdump`, part 2 | Could be deployed again, but its databases, images and instances would be gone |
| `rt01` | None | [Rebuilt from code](rebuild-router.md) |

All values are placeholders: Proxmox VE host `192.0.2.10`, router `192.0.2.2`, OpenStack VM
`198.51.100.20` with the ID `101`, restored copy with the ID `901`.

> **What has been tested.** Both parts were run in December 2026: the repository was cloned from
> the bundle and a secret decrypted, and a restored copy of `os-aio01` ran in place of the
> original. OpenStack was empty at that time, so no instance was restored. Not tested: a restore
> on another host, and the section "After losing the host".

> **Impact.** OpenStack is down for about a minute during the backup. During the restore test it
> is down while the VMs are swapped, a few minutes each way.

> **Keep the disk safe.** The backup of `os-aio01` contains the OpenStack passwords in plain
> text, because Kolla-Ansible stores them in `/etc/kolla` on the VM. Encrypt the disk or lock it
> away.

## Part 1: private repository

Run this on the control node, from the root of the private repository. A bundle is a single file
with the whole history, and Git can clone from it without a server. It contains only what is
committed, so `git status` must be clean first.

```sh
git status
git bundle create ~/homelab-private.bundle --all
```

Clone from it, fetch the submodule and decrypt a secret:

```sh
git clone ~/homelab-private.bundle /tmp/restore-test
git -C /tmp/restore-test submodule update --init
sops decrypt /tmp/restore-test/secrets/proxmox-api-token.sops.yaml > /dev/null && echo "secret readable"
rm -rf /tmp/restore-test
```

Then copy the file to the disk and check the copy with `git bundle verify <file>`.

## Part 2: OpenStack VM

Run this on the Proxmox VE host, best inside `tmux`, so that a lost connection does not stop it.

### 1. Mount the disk

The file system of the disk has the label `backup`.

```sh
sudo mkdir -p /mnt/backup
sudo mount LABEL=backup /mnt/backup
sudo mkdir -p /mnt/backup/vm
findmnt -T /mnt/backup/vm
```

`findmnt` must name the external disk. If it names the root file system of the host, the disk is
not mounted and the backup would fill the internal drive.

### 2. Back up the VM

```sh
sudo vzdump 101 --dumpdir /mnt/backup/vm --mode stop --compress zstd
```

`--mode stop` shuts the VM down and starts it again at once, while the copy is still running. The
databases are closed properly that way. The last line must say `Backup job finished successfully`.

### 3. Restore it as a copy

```sh
sudo qmrestore /mnt/backup/vm/<archive>.vma.zst 901 --storage local-lvm
sudo qm set 901 --onboot 0
```

Do not rename the copy. Cloud-init uses the name of the VM as hostname and would treat it as a
new machine.

### 4. Let the copy take over

> **Never run both VMs at the same time.** They have the same addresses, and the host has not
> enough memory for two of them. Do not run `tofu apply` until the test is over.

A copy without network would boot, but OpenStack would not start. So the original makes room:

```sh
sudo qm shutdown 101 --timeout 300
sudo qm list
```

Only when `101` is `stopped`:

```sh
sudo qm start 901
```

### 5. Verify

On the control node, about five minutes later:

```sh
ssh -J ansible@192.0.2.2 ansible@198.51.100.20 sudo docker ps --filter health=unhealthy
public/scripts/openstack-lab.sh compute service list
public/scripts/openstack-lab.sh network agent list
```

| Check | Expected |
|---|---|
| Unhealthy containers | none |
| Compute services | all `up` |
| Network agents | all alive |
| `sudo qm list` on the host | `101` stopped, `901` running |

The last row matters: from outside, both VMs look the same. Only the host shows which one answered.

### 6. Switch back and clean up

```sh
sudo qm shutdown 901 --timeout 300
sudo qm list
```

Only when `901` is `stopped`:

```sh
sudo qm start 101
```

Repeat the checks from step 5. When the original is healthy, delete the copy and release the disk.
Look at the ID twice, deleting is final:

```sh
sudo qm destroy 901 --purge
sudo umount /mnt/backup
```

## After losing the host

The order in which the parts fit together. This has not been tested as a whole.

1. Clone the private repository from the bundle, fetch the submodule, and put the age key in place.
   The clone still points to the bundle: `git remote set-url origin <address of the Git server>`.
2. Install and configure the host: [Fresh install to ready host](fresh-install.md).
3. Create the router again: [Rebuild the router VM](rebuild-router.md).
4. Restore `os-aio01` under its **old ID**, so that it still matches the OpenTofu state. Read the
   next `tofu plan` before you confirm anything.

## If something goes wrong

| Symptom | Way out |
|---|---|
| `mount` cannot find `LABEL=backup` | `lsblk -f` on the host: is the disk listed, and with which label? |
| `target is busy` when unmounting | a shell is still in that directory: `cd` and try again |
| Copy runs, but the APIs do not answer | wait a few minutes, then see [Reboot of the VM](../../openstack/README.md#reboot-of-the-vm) |
| Both VMs were started by mistake | `sudo qm stop 901` at once, then check the original |
