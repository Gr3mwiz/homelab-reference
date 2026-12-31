# OpenTofu

```
environments/lab/         VMs on the Proxmox VE host
environments/openstack/   what the administrator of OpenStack sets up
environments/workloads/   networks and instances inside OpenStack
modules/vm/               one Linux VM from a cloud image, set up by cloud-init
```

OpenTofu is started in an environment, never in a module. Each environment has its own state.
`scripts/tofu-lab.sh` is for `lab`, `scripts/tofu-openstack.sh` for the other two. Everything up to [OpenStack](#openstack) is about `lab`. It reads the version of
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

**After every `apply`, commit and push the state and `inventory/vms.json`**, and run `git pull`
before you start.
The state changes with every `apply`, even if nothing changed on the host.

## VMs

VMs are entries in the variable `vms` in the private `tofu/lab.tfvars`. Only the network needs
a decision, everything else has a default. A VM in the lab network:

```hcl
vms = {
  test01 = {
    network_interfaces = [
      { bridge = "vmbr1", ipv4_address = "198.51.100.10/24", ipv4_gateway = "198.51.100.1" },
    ]
    dns_servers = ["198.51.100.1"]
    jump_host   = "rt01"
  }
}
```

- **Several network cards:** one entry each. The first one is `eth0` in the VM, and Ansible
  connects to its address. Exactly one entry has the gateway.
- **Card without an address:** leave out `ipv4_address`, for example for a card that OpenStack
  takes over. Such cards must be at the end of the list. In the VM they are switched off and
  not named `eth1`; for OpenStack, the Ansible role `openstack_host` takes care of that.
- **CPU type:** `cpu_type = "host"` passes the CPU of the host through. Only VMs that run VMs
  themselves need it.
- **Fixed MAC address:** set `mac_address` if another device recognizes the VM by it, such as a
  router with an address reservation. Otherwise the VM gets a new one whenever it is created
  again.
- **DNS:** lab VMs cannot reach the DNS server of the host, so they need `dns_servers`.
- **Jump host:** with `jump_host`, the inventory for Ansible contains the way through that VM.
- **Router first:** a lab VM installs its guest agent from the internet on first boot. The
  router has to be up and configured before.

The router itself is in `terraform.tfvars.example`, the networks are in the
[network plan](../docs/network.md).

After `apply`, the output `vm_addresses` shows the address the guest agent reported from
inside the VM. Log in with `ssh ansible@<address>`, or `ssh -J ansible@<router> ansible@<address>`
behind the router; there is no password.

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
`groups = [...]` in `vms`. Ansible reads JSON files as inventory, so `scripts/tofu-lab.sh` saves
this output as `inventory/vms.json` after every successful `apply` or `destroy`. If the command
fails or you answer `no`, the file stays as it is; the next successful `apply` updates it. How
Ansible finds it: [`ansible/README.md`](../ansible/README.md#inventory).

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

## OpenStack

`environments/openstack/` prepares the cloud for its workloads, logged in as administrator:

| File | Creates |
|---|---|
| `project.tf` | project `workloads`, a user of the same name with the role `member`, limits for the project |
| `network.tf` | provider network with the range for floating IPs |
| `images.tf` | Debian 13 image |
| `flavors.tf` | sizes an instance can have |

The instances are in [an environment of their own](#instances), which only knows the user of the
project. Reasons: [ADR-0008](../docs/adr/0008-separate-opentofu-environments-for-openstack.md).

**What it needs** in the private repository, in addition to the files for
[`openstack-lab.sh`](../openstack/README.md#command-line):

| What | Where it comes from |
|---|---|
| Provider network | `tofu/openstack.tfvars`, see `environments/openstack/terraform.tfvars.example` |
| Password of the project user | `secrets/openstack-project.sops.yaml`, see below |
| Passphrase of the state | `secrets/tofu-state.sops.yaml`, the same as for `lab` |
| State | `tofu/state/openstack.tfstate`, created by the first `apply`; allow it in `.gitignore` |

Create the password once:

```sh
printf 'TF_VAR_project_password: "%s"\n' "$(openssl rand -hex 32)" |
  sops encrypt --filename-override secrets/openstack-project.sops.yaml /dev/stdin > secrets/openstack-project.sops.yaml
```

**Usage** is the same as for `lab`, with another script. Its first word is the environment:

```sh
public/scripts/tofu-openstack.sh openstack init
public/scripts/tofu-openstack.sh openstack plan
public/scripts/tofu-openstack.sh openstack apply
```

The script reaches the APIs through an SSH connection to the OpenStack VM, like
`openstack-lab.sh`. Commit and push the state after every `apply`.

- **Password.** It is not in the state, not even encrypted (`password_wo`). OpenTofu therefore
  cannot see that it changed: to replace it, write a new file as above and increase
  `project_password_version` by one.
- **Check the rights** of the project user: `public/scripts/openstack-lab.sh --os-cloud workloads network list`
  works, `... --os-cloud workloads user list` must end with `403`.
- **Do not press Ctrl+C during `apply`.** An object that is being created at that moment may
  exist in OpenStack, but not in the state.

**Image for the instances.** The control node downloads the image to `~/.terraform/image_cache`
and uploads it. OpenTofu then compares the SHA-512 with the value in `images.tf` and stops if it is
wrong. In that case, delete the file in the cache and run
`apply -replace=openstack_images_image_v2.debian_13`. The image is the same build as for the VMs
in `lab`; an update changes build and checksum in both `images.tf` files.

## Instances

`environments/workloads/` works as the user of the project, without the password of the
administrator:

| File | Content |
|---|---|
| `data.tf` | looks up provider network, image and flavors by name, creates nothing |
| `network.tf` | network of the project, router to the provider network |
| `security.tf` | security group: SSH and ping from the jump host only, metrics for the monitoring VM only |
| `instances.tf` | for each entry in `instances`: network card, instance, floating IP |

It needs `tofu/workloads.tfvars` in the private repository, see
`environments/workloads/terraform.tfvars.example`. Its state is `tofu/state/workloads.tfstate`;
allow it in `.gitignore`.

```sh
public/scripts/tofu-openstack.sh workloads init
public/scripts/tofu-openstack.sh workloads plan
public/scripts/tofu-openstack.sh workloads apply
```

`apply` ends with the floating IP of each instance. Log in through the router VM:
`ssh -J ansible@<router> ansible@<floating IP>`.

- **First boot** goes on for a while after `apply`: OpenStack reports an instance as active as soon
  as it is switched on. `openstack-lab.sh --os-cloud workloads console log show <name>` shows how
  far it is, and the fingerprints of its SSH host keys to compare at the first login.
- **User, SSH keys and image** only matter on first boot. Later changes in the code have no effect on
  existing instances.
- **Deleting:** remove the entry and run `apply`. The disk is deleted too. A new instance usually
  gets another floating IP.
- **Handover to Ansible:** after every successful `apply` or `destroy`, the script writes
  `inventory/instances.json`. Commit it together with the state. The [`base`
  role](../ansible/README.md#all-vms) then sets up the instance.
- **After a reboot of the OpenStack VM** the instances are off. `apply` starts them again. Run `plan`
  first: it must only show `power_state` changes. In a test, Neutron answered its first requests
  after a start with empty lists, and OpenTofu wanted to create existing networks again. In that
  case, do not apply, and repeat `plan`.

## Provider version

`versions.tf` allows a range, `.terraform.lock.hcl` pins the exact version with its
checksums and is committed. `init` refuses a provider that does not match. To update, change
the version in `versions.tf` if necessary, then record the checksums for Linux and macOS:

```sh
cd tofu/environments/lab   # or tofu/environments/openstack
tofu init -upgrade -backend=false
tofu providers lock -platform=linux_amd64 -platform=darwin_arm64
```

Read the changelog of [`bpg/proxmox`](https://github.com/bpg/terraform-provider-proxmox/blob/main/CHANGELOG.md)
first; before version 1.0, minor releases contain breaking changes. For OpenStack, it is the one of
[`openstack`](https://github.com/terraform-provider-openstack/terraform-provider-openstack/blob/main/CHANGELOG.md).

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
| `Resource postcondition failed` for the image | the downloaded image is damaged or not the expected one, see [OpenStack](#openstack) |
| `409` or `Duplicate entry` | the object exists, but not in the state, for example after Ctrl+C. Delete it with `scripts/openstack-lab.sh` or add it with `import` |
