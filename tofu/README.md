# OpenTofu

```
environments/lab/   the lab: provider configuration and everything that is created
modules/vm/         one Linux VM from a cloud image, set up by cloud-init
```

OpenTofu is started in an environment, never in a module. `lab` reads the version of
Proxmox VE as a connection check, downloads the cloud image and creates the VMs.

## What it needs

| What | Where it comes from |
|---|---|
| Address of the API, name of the node, SSH public keys, list of VMs | `*.tfvars` file in the private repository, see `environments/lab/terraform.tfvars.example` |
| API token | environment variable `PROXMOX_VE_API_TOKEN`, from `secrets/proxmox-api-token.sops.yaml`. Created by the `proxmox_host` role, see [`ansible/README.md`](../ansible/README.md#api-access-for-opentofu) |
| CA certificate of the host | file in the private repository, found through `SSL_CERT_DIR` |
| State | `tofu/state/lab.tfstate` in the private repository, encrypted, see [ADR-0005](../docs/adr/0005-encrypted-state-in-the-private-repository.md) |
| Passphrase of the state | environment variable `TF_VAR_state_passphrase`, from `secrets/tofu-state.sops.yaml` |

`scripts/tofu-lab.sh` collects all of this for a single run.

**Certificate.** Proxmox VE signs its own certificate, so no system trusts it by default.
Many examples switch the check off with `insecure = true`. Then the token would go to
anyone who answers at that address. Instead, copy the CA certificate of the host once, over
SSH, whose host key you have already verified:

```sh
mkdir -p tofu/ca
ssh ansible@192.0.2.10 sudo cat /etc/pve/pve-root-ca.pem > tofu/ca/pve-root-ca.crt
```

The certificate is not a secret, unlike the CA key, which stays on the host. On Linux,
`SSL_CERT_DIR` adds the directory to the CA bundle of the system. Set it for the `tofu`
command only, because other tools may treat it as a replacement. macOS ignores the variable;
add the certificate to the keychain there.

**State.** Create the directory and the passphrase once. The command never writes the
passphrase to disk in plain text:

```sh
mkdir -p tofu/state
printf 'TF_VAR_state_passphrase: "%s"\n' "$(openssl rand -hex 32)" |
  sops encrypt --filename-override secrets/tofu-state.sops.yaml /dev/stdin > secrets/tofu-state.sops.yaml
```

Do not repeat this once a state exists: a new passphrase cannot open the old state. The
`.gitignore` of the private repository must allow `tofu/state/lab.tfstate`.

## Usage

Run everything from the root of the private repository, which contains this one as `public/`:

```sh
public/scripts/tofu-lab.sh init
public/scripts/tofu-lab.sh plan
public/scripts/tofu-lab.sh apply
```

`init` is needed once per clone and after changes to the provider or the backend. `plan`
only reads. `apply` shows the plan and asks before it changes anything.

**After every `apply`, commit and push the state**, and run `git pull` before you start.
The state changes with every `apply`, even if nothing changed on the host.

## VMs

VMs are entries in the variable `vms` in the private `tofu/lab.tfvars`. Only the address needs
a decision, everything else has a default:

```hcl
vms = {
  test01 = {
    ipv4_address = "192.0.2.50/24"
    ipv4_gateway = "192.0.2.1"
  }
}
```

After `apply`, the output `vm_addresses` shows the address the guest agent reported from
inside the VM. Log in with `ssh ansible@<address>`; there is no password.

- **First boot** takes a few minutes, because the VM installs the guest agent and updates.
  `apply` waits for the agent, at most five minutes.
- **Changing** cores or memory restarts the VM. Disks can grow but not shrink.
- **Deleting:** remove the entry and run `apply`. The disk of the VM is deleted with it.
  `tofu destroy` deletes everything in this environment, including the cloud image.
- **User, SSH keys and address** are applied by cloud-init when the VM is created. Do not rely
  on changing them later; Ansible is responsible for a running VM.

Always read the plan before confirming. `must be replaced` means that the VM is deleted and
created again, without its data.

## Handover to Ansible

The output `ansible_inventory` lists all VMs in the group `vms`, plus the groups set with
`groups = [...]` in `vms`. Ansible reads JSON files as inventory:

```sh
public/scripts/tofu-lab.sh output -json ansible_inventory > /tmp/vms.json
uv run --project public ansible-playbook -i /tmp/vms.json public/ansible/playbooks/ping.yml
```

The output comes from the state, so it shows the result of the last `apply`. Phase 4 makes
this the regular inventory.

## Cloud image

`images.tf` names one exact build of the Debian 13 cloud image and its SHA-512 checksum. The
host downloads it itself and rejects it if the checksum is wrong. `latest` is not used: its
content changes, so two runs could give two different results.

VMs copy their disk from this image. There is no template VM, which would be one more object
to maintain. The host needs the `storage` part of the `proxmox_host` role first, see
[`ansible/README.md`](../ansible/README.md#host-configuration).

To update, choose a build from <https://cloud.debian.org/images/cloud/trixie/>, take the
checksum of `debian-13-genericcloud-amd64-<build>.qcow2` from its `SHA512SUMS`, and change
both values together. OpenTofu then replaces the file; existing disks are copies and are not
affected. Updates inside a running VM come from `apt`, not from a new image.

## Provider version

`versions.tf` allows a range, `.terraform.lock.hcl` pins the exact version with its
checksums and is committed. `init` refuses a provider that does not match. To update, change
the version in `versions.tf` if necessary, then record the checksums for Linux and macOS:

```sh
cd tofu/environments/lab
tofu init -upgrade -backend=false
tofu providers lock -platform=linux_amd64 -platform=darwin_arm64
```

Read the changelog of [`bpg/proxmox`](https://github.com/bpg/terraform-provider-proxmox/blob/main/CHANGELOG.md)
first; before version 1.0, minor releases contain breaking changes.

## If something goes wrong

| Message | Cause |
|---|---|
| `certificate signed by unknown authority` | CA certificate is missing in `tofu/ca`, or the host was reinstalled and has a new one |
| `HTTP 401` | token is wrong or was rotated |
| `must provide either username and password, an API token, or a ticket` | `tofu` started directly instead of through `scripts/tofu-lab.sh` |
| `storage 'local' is not configured for content-type 'import'` | run the Ansible role with `--tags storage` |
| `Backend initialization required` | run `init` first |
| `decryption failed for all provided methods` | wrong passphrase, or the state was damaged |
| `encountered unencrypted payload` | the state file is not encrypted; do not commit it |
