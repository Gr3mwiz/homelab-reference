# ADR-0010: Backups on a server outside the lab host

- **Status:** Accepted
- **Date:** 2027-01-02

## Context

So far, backups of the OpenStack VM are made by hand on an external disk. That works, as a restore
test has shown, but it depends on somebody remembering it. Backups are to run on a schedule. Two
risks matter most: the lab host fails, or somebody takes it over and deletes the backups too.

Options considered:

- **Keep `vzdump` with an external disk** – simple. But to run on its own, the disk would have to
  stay connected all the time, and every run copies everything again.
- **Proxmox Backup Server in the lab** – fails together with the lab host.
- **Proxmox Backup Server outside the lab host** – stores identical data only once, transfers only
  what has changed, checks old backups for damage and has its own permissions. Needs another
  machine.

## Decision

Proxmox Backup Server runs on a Debian server outside the lab host, set up by the role
`backup_server`.

- **The Proxmox VE host may add backups, but not delete them.** Its token has the role
  `DatastoreBackup` on one datastore. The server removes old backups itself.
- **The Proxmox VE host starts the connection,** not the lab. The lab still cannot reach anything
  outside ([ADR-0006](0006-router-vm-with-debian-and-nftables.md)).
- Only what cannot be rebuilt from code is backed up: the OpenStack VM.
- Backups are encrypted on the Proxmox VE host before they leave it, because the VM contains the
  OpenStack passwords in plain text. The key belongs in the private repository.
- The server is created by hand, not by OpenTofu. Otherwise the lab would need credentials for a
  machine outside it.
- The backups are on a disk of their own, so that a full one does not stop the system.

## Consequences

- An attacker on the lab host can add useless backups and fill the disk, but cannot remove the
  existing ones.
- Without the encryption key, the backups are worthless. It needs a copy outside both machines.
- The server sends an e-mail when a check fails, but not when no backup arrives, for example
  because the lab host is switched off. Somebody has to look at the date from time to time.
- Damage that hits both machines also hits the backups. That needs a copy in another place.
