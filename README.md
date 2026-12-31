# homelab-reference

A public **reference homelab**, built entirely as code:

```
Proxmox VE  →  OpenStack (Kolla-Ansible, all-in-one)  →  workloads
```

Provisioning is done with **OpenTofu**, configuration with **Ansible**.
The goal is learning and a portfolio: every piece should be small, reviewable and
explainable.

> **This is a lab, not a production environment.** Defaults favour clarity over
> resilience. Do not copy it into production without your own review.

## Status

Phase 6 (workloads on OpenStack) is complete and released as `v0.7.0`. The chain from the hardware
to a workload is code: OpenTofu creates the VMs and, logged in as an ordinary user of the cloud,
networks and instances in OpenStack. New instances appear in the Ansible inventory by themselves and
get the same baseline as every other VM. Prometheus and Grafana show the state of all of them. Next up:
Phase 7 – backup and recovery. See the [roadmap](docs/roadmap.md) for the phases, and the
[milestones](https://github.com/Gr3mwiz/homelab-reference/milestones) for open work.

## Architecture

```mermaid
flowchart TB
    control["Control node<br/>OpenTofu, Ansible, Kolla-Ansible"]
    internet(["Internet"])

    subgraph pve["Proxmox VE host"]
        rt["rt01<br/>router and firewall<br/>Debian, nftables"]
        lab[["Lab network"]]
        prov[["Provider network"]]
        mon["mon01<br/>Prometheus, Grafana"]
        subgraph aio["os-aio01"]
            services["OpenStack services<br/>in containers"]
            instances["Instances"]
        end
    end

    control -- "OpenTofu: creates VMs" --> pve
    control -- "SSH, jump host" --> rt
    internet --- rt
    rt --- lab
    rt --- prov
    lab --- mon
    lab --- services
    prov -- "floating IPs" --- instances
```

- **OpenTofu** creates the VMs through the API of Proxmox VE, with a token that has only the
  rights it needs.
- **Ansible** configures the host, the router and all VMs over SSH. **Kolla-Ansible** installs
  OpenStack the same way.
- **Inside OpenStack,** OpenTofu creates networks and instances, Ansible configures them.
- **The router is the only way out.** VMs and instances reach the internet, but no private
  networks outside their own. Networks, rules and tests are in the [network plan](docs/network.md).
- **Monitoring** runs in its own VM, so it keeps working when OpenStack does not. It alone may
  read the metrics of the other VMs.

## Key decisions

Three choices that shape the lab, each with its price. All decisions are in
[`docs/adr/`](docs/adr/).

**Router: Debian with nftables, not OPNsense.** The router uses the same image, the same
OpenTofu module and the same Ansible tooling as every other VM. It has been rebuilt from code
twice, and Git shows who changed which rule and when. OPNsense can be automated too, but is built
around its web interface. The price: no web interface, no graphs, no intrusion detection. A
company would need those, from a firewall product or from additional tools.
([ADR-0006](docs/adr/0006-router-vm-with-debian-and-nftables.md))

**Secrets: SOPS with age, not Ansible Vault or a secrets server.** Ansible and OpenTofu both need
secrets, and Ansible Vault is made for Ansible only. A server such as HashiCorp Vault would have
to run before the lab it helps to build. With SOPS, a diff shows which value changed, and every
device has its own key. The price: no log of who read a secret, and an extra script for
Kolla-Ansible. ([ADR-0004](docs/adr/0004-secrets-management-with-sops-and-age.md))

**OpenStack: Kolla-Ansible on Debian 13, not on Ubuntu 24.04.** Image and baseline role for
Debian were already in use, so there is one distribution to maintain instead of two. The price
showed in the reboot test: Kolla-Ansible writes kernel settings to a file that Debian 13 no
longer reads at boot, so the APIs were gone. The fix is in the code. Ubuntu might be the easier
choice today; a switch can wait until the lab is further along.
([ADR-0007](docs/adr/0007-openstack-release-and-guest-system.md))

## Limits

- **One host, one router.** If either fails, the lab is down. There is no high availability.
- **Backups by hand.** A restore of the OpenStack VM has been tested, see the
  [runbook](docs/runbooks/backup-and-restore.md). A schedule is planned.
- **Monitoring without alerts.** Prometheus and Grafana show the state of all VMs, but nobody is
  notified yet. The host itself is not included, see
  [ADR-0009](docs/adr/0009-monitoring-in-its-own-vm.md).
- **Little memory.** The OpenStack VM has 16 GB, enough for a few small instances.
- **Instances stay off after a reboot** of the OpenStack VM until OpenTofu starts them again.
- **Ready-made container images.** Kolla publishes them for testing; a production environment
  would build its own.

## Repository layout

```
docs/            ADRs, runbooks, network plan, roadmap
tofu/            modules/ and environments/
ansible/         roles/, playbooks/, inventory examples
openstack/       Kolla-Ansible: pinned tooling and example settings
scripts/         helper scripts (read-only diagnostics etc.)
.github/         CI workflows
```

## Principles

- **Everything as code.** No manual, undocumented changes.
- **Idempotent.** A second Ansible run reports no changes.
- **Pinned tooling.** Tool versions are pinned in the repo, not taken from the host.
- **Decisions are recorded** as ADRs in `docs/adr/`.
- **Show the *how*, not the *where*.** Generic hardening is documented openly;
  environment-specific details are not.

## No real data in this repository

This repository is public and contains only placeholders: documentation-reserved IP
ranges (RFC 5737), example hostnames and `*.example` files.
Real values (addresses, hostnames, credentials, state) live in a separate private
repository that includes this one as a Git submodule.

To use it yourself, copy each `*.example` file, fill in your own values and keep the
result out of version control.

## Tooling

Versions are pinned so that the same tools run on a laptop and in CI.

Prerequisite: [mise](https://mise.jdx.dev/), activated in your shell
(`mise activate`, see the [docs](https://mise.jdx.dev/getting-started.html)), then run `mise trust` once in the repo.


```bash
mise install    # OpenTofu, uv, gitleaks (.mise.toml)
uv sync         # ansible-core, ansible-lint, yamllint, pre-commit (pyproject.toml + uv.lock)
uv run ansible-galaxy collection install -r ansible/requirements.yml -p ansible/collections
```

All Python-based tools run via `uv run` (for example `uv run ansible-lint`), so the
pinned versions in `.venv` are used instead of anything installed system-wide.

## Getting started

Follow the runbook [Fresh install to ready host](docs/runbooks/fresh-install.md): from an
empty disk to a Proxmox VE host configured by Ansible. Details on inventory, playbooks and
the `proxmox_host` role are in [`ansible/README.md`](ansible/README.md).

Then create VMs with OpenTofu: connection to the host, encrypted state, cloud image and the
VM module are described in [`tofu/README.md`](tofu/README.md). The first VM is the router: see
the [network plan](docs/network.md) and the [`router` role](ansible/README.md#router). Every VM
then gets the [`base` role](ansible/README.md#all-vms).

Finally, install OpenStack in its own VM, see [`openstack/README.md`](openstack/README.md), and
create instances in it, see [`tofu/README.md`](tofu/README.md#openstack). To see how all of them are
doing, add the [monitoring VM](ansible/README.md#monitoring).

## How this was built

This project is built with AI assistance. [Claude](https://claude.com/claude-code)
works as a pair programmer: it proposes changes, explains the reasoning and writes
drafts. The maintainer reviews every change, runs everything themselves and must be
able to explain every line.

Working agreements for the AI assistant are kept in [`CLAUDE.md`](CLAUDE.md), and
changes go through feature branches and pull requests, with pre-commit checks as
quality gates.

## License

[MIT](LICENSE)
