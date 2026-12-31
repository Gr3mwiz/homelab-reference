# ADR-0009: Monitoring in its own VM

- **Status:** Accepted
- **Date:** 2026-12-31

## Context

The lab consists of a router, a VM with OpenStack, and instances inside OpenStack. So far, nobody
notices when one of them runs out of memory or disk space. Prometheus is to collect these values.
It fetches them from every machine itself, so its place in the network matters.

Options considered:

- **An instance in OpenStack** – a real workload on the own cloud. But it goes down together with
  OpenStack, exactly when its data is needed, and instances cannot reach the lab network.
- **On the router** – reaches every network. But the router should do as little as possible.
- **Its own VM in the lab network** – independent of OpenStack. Costs 2 GB of memory; 13 GB were
  available on the host.

## Decision

A VM in the lab network, `mon01`, runs Prometheus and Grafana. OpenTofu creates it, Ansible configures it.

- Every VM runs the Node Exporter. Its port is open for `mon01` only.
- Prometheus listens on the VM itself only, because it has no login. Access is through SSH.
- Both come from the Debian repositories, not as containers. The daily security updates then cover
  them like everything else. The price: older versions than upstream.
- Grafana shows the values and also listens on the VM itself only. Debian has no package for it, so it
  comes from the repository of the manufacturer, limited to this one package and major version. A
  container would have needed Docker on `mon01` and its own way of updating.
- **The Proxmox VE host is not monitored from the lab.** It is in the upstream network, which the
  lab must not reach ([ADR-0006](0006-router-vm-with-debian-and-nftables.md)). Its metrics are not
  worth an exception to that rule.

## Consequences

- When OpenStack fails, the values up to that moment are still there.
- When the host or `mon01` fails, nobody notices. That needs a check from outside the lab.
- Instances need an additional rule on the router, because the lab cannot reach the provider
  network otherwise: one source, one port.
