# ADR-0006: Router VM with Debian and nftables

- **Status:** Accepted
- **Date:** 2026-12-22

## Context

So far, a VM is connected to the same network as the Proxmox VE host. For experiments this is
too open: a misconfigured or compromised lab VM could reach every other device there. OpenStack
also needs a network of its own for floating IPs.

The host has one network card, and there is no VLAN-capable switch or router in front of it.
The separation therefore has to happen inside the host.

Options considered:

- **No separate network, only the Proxmox VE firewall per VM** – no extra VM. But every VM
  stays in the upstream network, and the separation depends on correct rules for each of them.
- **The host itself as router** – no extra VM either. But the most important machine would
  then forward and filter lab traffic, and a mistake in the rules could cut off access to it.
- **Router VM with OPNsense** – a complete firewall with a web interface. It needs its own
  installation image instead of the existing cloud image, and its configuration is made for
  the web interface, which makes it harder to keep as reviewable code.
- **Router VM with Debian and nftables** – the same image, OpenTofu module and Ansible tooling
  as every other VM. No web interface; every rule has to be written and understood.
- **Hardware gateway with VLANs** – separates physical devices as well, and does not depend on
  the host. Costs money, and changes the network outside the lab.

## Decision

A **Debian 13 VM with nftables** (`rt01`) connects the lab to the outside. OpenTofu creates it,
an Ansible role configures it.

- The lab and the OpenStack provider network are bridges without a physical port. The host has
  no address on them.
- Default deny. The lab reaches the internet, but no private networks.
- Ansible creates the bridges, not OpenTofu. The API requires `Sys.Modify` on the node for
  this, which the OpenTofu token deliberately does not have.
- SSH access to lab VMs goes through `rt01` as jump host.

Addresses and rules are in the [network plan](../network.md).

## Consequences

- The whole router is code: it can be reviewed, tested and rebuilt without a backup of its
  configuration.
- No intrusion detection, no graphs, no web interface. Troubleshooting happens with `nft`,
  `tcpdump` and the journal.
- `rt01` is a single point of failure. If it is down, lab VMs have no internet and no SSH
  access; the console in Proxmox VE still works.
- A mistake in the rules can lock Ansible out of `rt01`. The role has to check the rules before
  loading them and restore the old ones if a new login fails.
- Traffic between VMs in the same network does not pass `rt01` and is not filtered by it.
- A hardware gateway can still be added later. The lab network stays, only its way out changes.
