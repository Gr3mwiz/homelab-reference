# Network plan

All lab VMs live in their own network behind a router VM. They reach the internet, but not
the network the Proxmox VE host is connected to. The reasons for this design are in
[ADR-0006](adr/0006-router-vm-with-debian-and-nftables.md).

> **Status:** The bridges are created by the `proxmox_host` role, see
> [`ansible/README.md`](../ansible/README.md#host-configuration), the router VM by OpenTofu, and
> its rules by the [`router` role](../ansible/README.md#router).

All addresses are documentation ranges (RFC 5737). Real ones are in the private repository.

## Overview

```mermaid
flowchart TB
    internet(["Internet"])
    gateway["Upstream router"]
    control["Control node"]
    pve["pve01<br/>Proxmox VE host"]
    up[["Upstream network · vmbr0<br/>192.0.2.0/24"]]
    rt["rt01<br/>router VM"]
    lab[["Lab network · vmbr1<br/>198.51.100.0/24"]]
    prov[["Provider network · vmbr2<br/>203.0.113.0/24"]]
    vms["Lab VMs"]
    mon["mon01<br/>monitoring"]
    aio["os-aio01<br/>OpenStack"]

    internet --- gateway
    gateway -- "192.0.2.1" --- up
    control --- up
    pve -- "192.0.2.10" --- up
    up -- "192.0.2.2" --- rt
    rt -- "198.51.100.1" --- lab
    rt -- "203.0.113.1" --- prov
    lab --- vms
    lab --- mon
    lab --- aio
    prov --- aio
```

Boxes with double sides are networks.

## Networks

| Network | Bridge | Subnet | Address of `rt01` | Purpose |
|---|---|---|---|---|
| Upstream | `vmbr0` | `192.0.2.0/24` | `192.0.2.2` | Existing network with the host and the way to the internet |
| Lab | `vmbr1` | `198.51.100.0/24` | `198.51.100.1` | All lab VMs, including the management side of OpenStack |
| OpenStack provider | `vmbr2` | `203.0.113.0/24` | `203.0.113.1` | Floating IPs of OpenStack instances |

- **A bridge is a virtual switch inside the host.** `vmbr0` is connected to the network card.
  `vmbr1` and `vmbr2` have no physical port, so traffic can only leave them through `rt01`.
- **The host gets no address on `vmbr1` and `vmbr2`**, not even the IPv6 link-local address
  Linux normally assigns by itself. Otherwise lab VMs could reach the host directly, past
  the router.
- **The host also drops traffic for its other addresses there.** Linux answers for all its
  addresses on every interface. A lab VM that gives itself an address from the upstream
  network could otherwise reach the host through `vmbr1`. The kernel setting `rp_filter`
  prevents that.
- **Only `rt01` is connected to `vmbr0`.** Any other VM there would bypass the separation.
- **`rt01` keeps its upstream address permanently.** It must be outside the DHCP range of the
  upstream router, or reserved there.
- **Lab VMs get static addresses** from cloud-init, with `rt01` as gateway and DNS server.
  There is no DHCP server.
- **OpenStack uses its card in the provider network without an address.** It hands out the
  floating IPs itself, from `203.0.113.100` to `203.0.113.199`. `203.0.113.1` is the gateway and
  DNS server of that network.
- **Instances have a network of their own** inside OpenStack, not shown above. A router in OpenStack
  connects it to the provider network. Only their floating IPs are visible outside.
- **IPv4 only.** `rt01` does not forward IPv6. It may still get an IPv6 address of its own from
  the upstream router. The firewall therefore covers IPv6 too and accepts only the messages
  that keep that address working, no SSH and no ping.

## Traffic rules

Everything is denied unless a row allows it. Replies to allowed connections always pass.

| From | To | Allowed |
|---|---|---|
| Lab | Internet | Yes, with NAT behind the upstream address of `rt01` |
| Lab | Upstream and all other private networks | **No** |
| Lab | `rt01` | DNS and ping; metrics (port 9100) from the monitoring VM only |
| Upstream | `rt01` | SSH and ping |
| Upstream | Lab, provider | No direct access, see below |
| Provider | Internet | Yes, with NAT behind the upstream address of `rt01` |
| Provider | Lab, upstream and all other private networks | **No** |
| Provider | `rt01` | DNS and ping |
| Lab | Provider | Metrics (port 9100) from the monitoring VM only |
| Lab VM | Another lab VM | Only ping and the ports opened for it, enforced by the VM itself |
| `rt01` | Lab, provider, upstream, internet | Yes: jump host, DNS forwarding, updates |

- **Order matters.** To the router, the upstream network is just another destination on the
  way to the internet. The rule that blocks private networks must come before the rule that
  allows the internet.
- **NAT is not the protection.** It only makes replies find their way back, because the
  upstream router does not know the lab network. The separation comes from the filter rules.
- **Between lab VMs,** the traffic never reaches `rt01`. Every VM therefore has its own firewall,
  see [`ansible/README.md`](../ansible/README.md#all-vms).
- **What the rules cannot see:** the public address of the upstream router is part of the
  internet. If that router offers a service on this address to its own network as well, the lab
  can reach it there. Keep remote access and port forwardings on it off, or protected.
- **Instances are the least trusted part.** They may run anything, so they get the same limits as
  lab VMs and cannot reach the lab, where the OpenStack APIs are.

## Access from the control node

SSH and Ansible use `rt01` as a jump host:

```
Host rt01
    HostName 192.0.2.2
    User ansible

Host 198.51.100.*
    User ansible
    ProxyJump rt01
```

The control node connects to `rt01`, and `rt01` opens the connection to the lab VM. The
session to the VM is encrypted end to end inside it, and the private key stays on the control
node. Agent forwarding is not needed.

Nothing has to change on the upstream router, and no rule from upstream to the lab is needed:
from the VM's point of view, the connection comes from `rt01`. Web interfaces can be reached
the same way with an SSH tunnel (`ssh -L`). Instances with a floating IP work like lab VMs:
`ssh -J rt01 <user>@<floating IP>`.

## How the separation was checked

A rule set is only proven if the forbidden paths are tested too. From a test VM in the lab, in
December 2026, all with the expected result:

| Test | Expected |
|---|---|
| Resolve a name, open an internet page | works |
| Ping `rt01` | works |
| SSH to `rt01` | blocked |
| Web interface of the Proxmox VE host | blocked |
| Web interface of the upstream router | blocked |
| Another server in the upstream network | blocked |
| Public address of the upstream router, common service ports | blocked |

- The blocked TCP targets were open from `rt01` at the same time. Without this comparison, a
  target that is switched off would look like a working firewall.
- The result was the same after a reboot of `rt01` and after
  [rebuilding it from code](runbooks/rebuild-router.md).
- Monitoring opened one port for one VM. From another lab VM, the metrics of `rt01`, `mon01` and an
  instance stayed blocked, and so did those of `mon01` from an instance.
- SSH over IPv6: the service on `rt01` listens there, but did not answer from the upstream
  network.
