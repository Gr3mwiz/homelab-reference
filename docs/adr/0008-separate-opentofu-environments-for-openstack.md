# ADR-0008: Separate OpenTofu environments for OpenStack

- **Status:** Accepted
- **Date:** 2026-12-31

## Context

OpenTofu already creates the VMs on the Proxmox VE host. In phase 6 it also manages what is
inside OpenStack. Two different roles are involved there: an administrator provides projects,
networks, images and flavors, and a user of the cloud runs instances with them.

Options considered:

- **Everything in the existing environment `lab`** – one state, one command. But OpenTofu could
  then no longer plan the router while OpenStack is down, although OpenStack depends on the router.
- **One environment for OpenStack, always as administrator** – simple. But every change to an
  instance would run with rights over the whole cloud.
- **Two environments for OpenStack, one per role** – like in a company, where these are often two
  teams. More files, and one more state to commit.

## Decision

Two environments next to `lab`, each with its own state:

| Environment | Logged in as | Manages |
|---|---|---|
| `openstack` | administrator | project, user, limits, provider network, image, flavors |
| `workloads` (follows) | user of the project, role `member` | network, router, security groups, instances |

- `workloads` looks up image, flavor and provider network by name and does not read the state of
  `openstack`.
- The state files are stored and encrypted as described in
  [ADR-0005](0005-encrypted-state-in-the-private-repository.md), with the same passphrase.
- The password of the project user is a write-only argument, so it is not in any state.
- The project has limits. By default its instances get 6 GB of memory together, because about
  8 GB were free in the OpenStack VM after the installation.

## Consequences

- A mistake in `workloads` cannot damage the cloud itself or another project.
- `workloads` can be deleted and created again without uploading the image again.
- Order matters: `lab`, then the installation of OpenStack, then `openstack`, then `workloads`.
  Deleting works the other way round.
- An instance that needs more than the limits needs a change in `openstack` first. That is
  intended.
