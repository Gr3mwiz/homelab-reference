# Runbook: rebuild the router VM

Delete `rt01` and create it again from code, for example after a broken update or when its
state is unclear. There is no backup to restore: OpenTofu creates the VM, the `router` role
configures it.

All values are placeholders: Proxmox VE host `192.0.2.10`, router `192.0.2.2`, a lab VM
`198.51.100.10`. Run everything from the root of the private repository.

> **What has been tested.** Steps 1 to 5 were run on the lab host in December 2026, with a
> running lab VM behind the router. The checks gave the same result before and after. Not
> tested: the case in step 1 where the VM is already gone.

> **Impact.** Until step 4 is done, lab VMs have no internet and cannot be reached over SSH.
> The upstream network is not affected.

## Before you start

- `git pull`, and nothing left to commit in the private repository
- The SSH key of the automation user is loaded: `ssh-add -l`
- The entry of `rt01` in `tofu/lab.tfvars` has a fixed `mac_address`, so that an address
  reservation on the upstream router still matches

## 1. Replace the VM

```sh
public/scripts/tofu-lab.sh apply -replace='module.vm["rt01"].proxmox_virtual_environment_vm.this'
```

Read the plan before you confirm. It must say `1 to add, 0 to change, 1 to destroy` and name
only `rt01`. Then commit and push the state.

If the VM was already deleted by hand, leave out `-replace`: OpenTofu notices that it is
missing and creates it again.

## 2. Check the new host key

The new VM has a new SSH host key. It has no password either, so you cannot log in on the
console to look the key up. Ask through the Proxmox VE host instead, whose key you already
trust. `qm list` shows the ID of the VM:

```sh
ssh-keygen -R 192.0.2.2
ssh ansible@192.0.2.10 sudo qm list
ssh ansible@192.0.2.10 sudo qm guest exec <ID> -- /usr/bin/ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
```

## 3. Wait for the first boot

```sh
ssh ansible@192.0.2.2 cloud-init status --wait
```

SSH shows the fingerprint of the host key. Accept it only if it matches step 2. Continue when
the command prints `status: done`.

## 4. Configure the router

```sh
uv run --project public ansible-playbook public/ansible/playbooks/site.yml --limit router
```

This applies the `router` role and then the `base` role, which every VM gets.

A second run must report `changed=0`. The `apply` in step 1 wrote `inventory/vms.json` again, but
its content stays the same, because the address does not change.

## 5. Verify

Run the same test on the router and on a lab VM. The router may reach everything; if a target
does not answer there, its result from the lab proves nothing.

```sh
cat > /tmp/check.sh <<'EOF'
for target in 203.0.113.10/443 192.0.2.1/80 192.0.2.10/8006 198.51.100.1/22; do
  timeout 5 bash -c "</dev/tcp/$target" 2>/dev/null && echo "$target open" || echo "$target blocked"
done
EOF
ssh ansible@192.0.2.2 bash -s < /tmp/check.sh
ssh -J ansible@192.0.2.2 ansible@198.51.100.10 bash -s < /tmp/check.sh
```

| Target | Router | Lab VM |
|---|---|---|
| A server on the internet | open | open |
| Web interface of the upstream router | open | **blocked** |
| Web interface of the Proxmox VE host | open | **blocked** |
| SSH on the router | open | **blocked** |

Use a real server on the internet for the first target; the address above is a placeholder.

## If something goes wrong

| Symptom | Way out |
|---|---|
| Plan contains more than `rt01` | answer `no` and find out why first |
| `Permission denied (publickey)` | SSH key not loaded: `ssh-add` |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | expected here, see step 2 |
| Ansible stops at "Log in again through the firewall" | wait three minutes, the router restores the previous rules; then fix the rules and run it again |
| Lab VM has no internet | on the router: `sudo nft list ruleset`, `sysctl net.ipv4.ip_forward`, `systemctl status dnsmasq` |
