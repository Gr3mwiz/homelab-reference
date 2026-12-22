# OpenTofu

```
environments/lab/   the lab: provider configuration and everything that is created
modules/            reusable modules (follow in phase 2)
```

OpenTofu is started in an environment, never in a module. At the moment `lab` only reads
the version of Proxmox VE, which proves that address, certificate and API token work.

## What it needs

| What | Where it comes from |
|---|---|
| Address of the API | `*.tfvars` file in the private repository, see `environments/lab/terraform.tfvars.example` |
| API token | environment variable `PROXMOX_VE_API_TOKEN`, decrypted by `sops exec-env` for one command. Created by the `proxmox_host` role, see [`ansible/README.md`](../ansible/README.md#api-access-for-opentofu) |
| CA certificate of the host | file in the private repository, found through `SSL_CERT_DIR` |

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

## Usage

Run everything from the root of the private repository, which contains this one as `public/`:

```sh
tofu -chdir=public/tofu/environments/lab init

SSL_CERT_DIR=$PWD/tofu/ca sops exec-env secrets/proxmox-api-token.sops.yaml \
  'tofu -chdir=public/tofu/environments/lab plan -var-file=$PWD/tofu/lab.tfvars'
```

`-chdir` makes OpenTofu resolve paths from the environment directory, hence the absolute
paths with `$PWD`. `init` downloads the provider and is needed once per clone and after
provider updates.

Do not run `tofu apply` yet: where the state is stored is decided in the next step of
phase 2.

## Provider version

`versions.tf` allows a range, `.terraform.lock.hcl` pins the exact version with its
checksums and is committed. `init` refuses a provider that does not match. To update, change
the version in `versions.tf` if necessary, then record the checksums for Linux and macOS:

```sh
cd tofu/environments/lab
tofu init -upgrade
tofu providers lock -platform=linux_amd64 -platform=darwin_arm64
```

Read the changelog of [`bpg/proxmox`](https://github.com/bpg/terraform-provider-proxmox/blob/main/CHANGELOG.md)
first; before version 1.0, minor releases contain breaking changes.

## If something goes wrong

| Message | Cause |
|---|---|
| `certificate signed by unknown authority` | `SSL_CERT_DIR` is missing or points to the wrong directory |
| `HTTP 401` | token is wrong or was rotated |
| `must provide either username and password, an API token, or a ticket` | started without `sops exec-env` |
| `Given variables file ... does not exist` | relative path after `-var-file`, use `$PWD/...` |
