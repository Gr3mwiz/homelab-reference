#!/usr/bin/env bash
# Create the GitHub labels, milestones (one per phase) and issues that mirror
# docs/roadmap.md. Issues as code: the backlog can be reviewed in a pull request
# and recreated in a fork.
#
# Idempotent: labels are created or updated; milestones and issues are only
# created if no milestone/issue with the same title exists (open or closed).
# Completed roadmap items are not created as issues.
#
# Usage:
#   scripts/bootstrap-github-issues.sh            # dry run: show what would change
#   scripts/bootstrap-github-issues.sh --apply    # make the changes
#
# Requirements: GitHub CLI (gh), logged in with write access to the repository.
# Target repository: $GH_REPO, default Gr3mwiz/homelab-reference.
set -euo pipefail

REPO="${GH_REPO:-Gr3mwiz/homelab-reference}"
APPLY=false

case "${1:-}" in
  --apply) APPLY=true ;;
  "") ;;
  -h | --help)
    sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
    ;;
  *)
    echo "Unknown argument: $1 (use --apply or --help)" >&2
    exit 2
    ;;
esac

command -v gh > /dev/null || {
  echo "GitHub CLI (gh) not found" >&2
  exit 1
}
gh auth status --hostname github.com > /dev/null 2>&1 || {
  echo "gh is not logged in (run: gh auth login)" >&2
  exit 1
}

if $APPLY; then
  echo "Applying changes to $REPO"
else
  echo "Dry run for $REPO (use --apply to make changes)"
fi

created=0
skipped=0

# --- Existing state (read once) ---------------------------------------------

mapfile -t existing_milestones < <(
  gh api --paginate "repos/$REPO/milestones?state=all&per_page=100" --jq '.[].title'
)
mapfile -t existing_issues < <(
  gh issue list --repo "$REPO" --state all --limit 1000 --json title --jq '.[].title'
)

contains() { # contains NEEDLE ITEM... -> exit 0 if NEEDLE is one of ITEMs
  local needle="$1" item
  shift
  for item in "$@"; do [[ "$item" == "$needle" ]] && return 0; done
  return 1
}

# --- Labels ------------------------------------------------------------------

label() { # label NAME COLOR DESCRIPTION
  if $APPLY; then
    gh label create "$1" --repo "$REPO" --color "$2" --description "$3" --force > /dev/null
  fi
  echo "  label      $1"
}

echo "Labels (created or updated):"
label ansible 1f6feb "Ansible roles, playbooks and inventory"
label opentofu 7b42bc "OpenTofu modules and environments"
label proxmox e57000 "Proxmox VE host"
label openstack d73a4a "OpenStack (Kolla-Ansible)"
label networking 0e8a16 "Bridges, routing, firewall VM"
label security b60205 "Hardening, secrets, least privilege"
label monitoring fbca04 "Metrics, alerts, notifications"
label backup 5319e7 "Backup and restore"
label documentation 0075ca "Docs, runbooks, diagrams"
label adr c5def5 "Architecture decision record"
label ci 1d76db "CI workflows and quality gates"
label tooling bfd4f2 "Repository tooling, hooks and scripts"
label release 006b75 "Release of a completed phase"
label optional ededed "Nice to have, not required for the phase"
label idea d4c5f9 "Backlog idea, not yet planned"

# --- Milestones --------------------------------------------------------------

milestone() { # milestone TITLE DESCRIPTION
  if contains "$1" "${existing_milestones[@]}"; then
    echo "  skip       $1 (exists)"
    skipped=$((skipped + 1))
    return
  fi
  if $APPLY; then
    gh api --method POST "repos/$REPO/milestones" -f title="$1" -f description="$2" > /dev/null
  fi
  echo "  milestone  $1"
  created=$((created + 1))
}

M0="v0.1.0 Foundation"
M1="v0.2.0 Proxmox from scratch"
M2="v0.3.0 VMs as code"
M3="v0.4.0 Networking"
M4="v0.5.0 Baseline configuration"
M5="v0.6.0 OpenStack"
M6="v0.7.0 Workloads on OpenStack"
M7="v0.8.0 Backup and recovery"
M8="v1.0.0 Portfolio polish"

echo "Milestones:"
milestone "$M0" "Phase 0: repository, rules, quality gates, private companion repository"
milestone "$M1" "Phase 1: documented installation and Ansible-managed Proxmox host"
milestone "$M2" "Phase 2: VMs provisioned with OpenTofu (bpg/proxmox)"
milestone "$M3" "Phase 3: segmented lab network on a single NIC"
milestone "$M4" "Phase 4: baseline Ansible configuration for every VM"
milestone "$M5" "Phase 5: OpenStack all-in-one with Kolla-Ansible"
milestone "$M6" "Phase 6: workloads on OpenStack, monitoring"
milestone "$M7" "Phase 7: backups and a tested restore"
milestone "$M8" "Phase 8: documentation site, polish, v1.0.0"

# --- Issues ------------------------------------------------------------------

# issue MILESTONE LABELS TITLE  (body from stdin; MILESTONE may be empty)
issue() {
  local milestone="$1" labels="$2" title="$3" body
  body="$(cat)"$'\n\n'"---"$'\n'"Tracked in [docs/roadmap.md](https://github.com/$REPO/blob/main/docs/roadmap.md)."
  if contains "$title" "${existing_issues[@]}"; then
    echo "  skip       $title (exists)"
    skipped=$((skipped + 1))
    return
  fi
  if $APPLY; then
    local args=(--repo "$REPO" --title "$title" --body "$body")
    [[ -n "$milestone" ]] && args+=(--milestone "$milestone")
    local label_list lbl
    IFS=',' read -ra label_list <<< "$labels"
    for lbl in "${label_list[@]}"; do args+=(--label "$lbl"); done
    gh issue create "${args[@]}"
    sleep 1 # stay clear of GitHub's secondary rate limit for content creation
  else
    echo "  issue      [${milestone:-no milestone}] $title  ($labels)"
  fi
  created=$((created + 1))
}

echo "Issues:"

# Phase 0 – Foundation (completed items are not created)
issue "$M0" tooling "GitHub issues and milestones for the roadmap" << 'EOF'
Mirror the roadmap as labels, one milestone per phase and one issue per open item,
created by `scripts/bootstrap-github-issues.sh` (idempotent, dry run by default).

Done when:
- [ ] Script reviewed and merged
- [ ] Labels, milestones and issues exist on GitHub
- [ ] Roadmap links to the milestones
EOF

issue "$M0" security,tooling "Private companion repository: submodule and encrypted secrets" << 'EOF'
Wire up the private repository described in ADR-0002: it includes this repository as a
Git submodule and holds only environment-specific data, encrypted with SOPS + age (ADR-0004).

Done when:
- [ ] Submodule added and pinned to a commit of this repository
- [ ] Folder layout for real values (inventory, variables, secrets)
- [ ] `.sops.yaml` with one age key per device plus an offline backup key
- [ ] A test secret can be encrypted, committed and decrypted on the control node
- [ ] No remote of one repository points to the other
EOF

issue "$M0" release "Release v0.1.0 – Foundation" << 'EOF'
Done when:
- [ ] All Phase 0 items in the roadmap are ticked
- [ ] Signed tag `v0.1.0` on `main`
- [ ] GitHub release with short notes (what the foundation contains)
EOF

# Phase 1 – Proxmox from scratch
issue "$M1" documentation,proxmox "Docs: BIOS settings and ISO installation" << 'EOF'
Document the firmware settings (VT-x, VT-d, boot order) and the Proxmox VE installation
from ISO: filesystem choice for a single disk, network and hostname – placeholder values only.

Done when:
- [ ] Guide under `docs/` with placeholder values (RFC 5737, `lab.example`)
- [ ] Result check documented: web UI reachable, SSH as root works
EOF

issue "$M1" proxmox,optional "Optional: answer.toml.example for the automated installer" << 'EOF'
Provide an example answer file for the Proxmox automated installer so a reinstall can be
unattended. Real values stay in the private repository.

Done when:
- [ ] `answer.toml.example` with placeholder values and comments
- [ ] Short how-to: building the ISO and where the real file lives
EOF

issue "$M1" ansible "Ansible skeleton: ansible.cfg and inventory example" << 'EOF'
Done when:
- [ ] `ansible/ansible.cfg` with sensible defaults (inventory path, roles path, no cows)
- [ ] `ansible/inventory/hosts.yml.example` with placeholder host `pve01`
- [ ] Collections from `ansible/requirements.yml` install into a local path
- [ ] ansible-lint passes
EOF

issue "$M1" ansible,security "Bootstrap playbook: automation user, SSH key, sudo" << 'EOF'
One-time playbook that runs as root (password) on a fresh host and creates the
automation user. Afterwards only key-based access is used.

Done when:
- [ ] Automation user with SSH public key and sudo rights
- [ ] Playbook is idempotent
- [ ] Documented how it is run once and what changes afterwards
EOF

issue "$M1" ansible,proxmox "Role proxmox_host: package repositories, updates, base packages" << 'EOF'
Done when:
- [ ] Enterprise repositories disabled, `pve-no-subscription` enabled (deb822 format)
- [ ] Full upgrade; reboot only when a new kernel was installed
- [ ] Base packages installed from a documented list
EOF

issue "$M1" ansible,proxmox,security "Role proxmox_host: time, locale, SSH hardening" << 'EOF'
Done when:
- [ ] chrony, time zone and locale configured
- [ ] SSH: password login off, `PermitRootLogin prohibit-password` (Proxmox needs root SSH internally – reason documented)
EOF

issue "$M1" ansible,proxmox "Role proxmox_host: nested virtualization and optional IOMMU" << 'EOF'
Nested KVM is a prerequisite for the OpenStack all-in-one VM in phase 5.

Done when:
- [ ] `kvm_intel nested=1` active and verified
- [ ] Optional IOMMU kernel parameters behind a variable (default off)
EOF

issue "$M1" ansible,proxmox,security,monitoring "Role proxmox_host: firewall, notifications, SMART monitoring" << 'EOF'
Done when:
- [ ] Proxmox firewall enabled with datacenter rules for web UI and SSH from a configurable source network
- [ ] Notification target configured (variables, no real endpoints in this repository)
- [ ] SMART monitoring for the system disk
EOF

issue "$M1" ansible,proxmox,security "Role proxmox_host: least-privilege API user and token for OpenTofu" << 'EOF'
Done when:
- [ ] Dedicated user, custom role with only the privileges OpenTofu needs, API token
- [ ] Privilege list documented with reasons
- [ ] Token secret stored encrypted in the private repository only
EOF

issue "$M1" ansible,ci "Idempotency proof for proxmox_host" << 'EOF'
Done when:
- [ ] A second playbook run reports `changed=0`
- [ ] How to verify is documented; optionally Molecule scenario
EOF

issue "$M1" adr,documentation "ADR-0001 Proxmox VE and ADR-0003 OpenStack deployment method" << 'EOF'
Record the two decisions already taken: Proxmox VE as hypervisor and Kolla-Ansible
all-in-one in a VM as OpenStack deployment method (with alternatives considered).

Done when:
- [ ] `docs/adr/0001-*.md` and `docs/adr/0003-*.md` merged
EOF

issue "$M1" documentation,proxmox "Runbook: fresh install to ready host" << 'EOF'
Done when:
- [ ] Step-by-step runbook from blank disk to a configured host (install → bootstrap → role)
- [ ] Every step reproducible with placeholder values
EOF

issue "$M1" release "Release v0.2.0 – Proxmox from scratch" << 'EOF'
Done when:
- [ ] All Phase 1 items done
- [ ] Signed tag `v0.2.0` and GitHub release notes
EOF

# Phase 2 – OpenTofu: VMs as code
issue "$M2" opentofu "OpenTofu provider configuration (bpg/proxmox)" << 'EOF'
Done when:
- [ ] Provider pinned with a lock file
- [ ] Variables documented with `description`, `*.tfvars.example` with placeholders
- [ ] Credentials passed via environment (SOPS), never in files of this repository
EOF

issue "$M2" adr,opentofu,security "ADR: OpenTofu state strategy" << 'EOF'
State contains secrets in plain text and must never be committed.
Compare options (local + encrypted backup, HTTP backend, S3-compatible, state encryption).

Done when:
- [ ] ADR with decision and consequences merged
- [ ] Chosen backend configured
EOF

issue "$M2" opentofu,proxmox "Cloud image and cloud-init template" << 'EOF'
Done when:
- [ ] Cloud image downloaded and verified (checksum)
- [ ] Cloud-init snippets storage configured
- [ ] Template or image reference usable by the VM module
EOF

issue "$M2" opentofu "Module modules/vm and a first test VM" << 'EOF'
Done when:
- [ ] Reusable module with documented inputs and outputs
- [ ] Test VM created, reachable via SSH key and destroyed again with `tofu destroy`
- [ ] `tofu fmt` and `tofu validate` clean
EOF

issue "$M2" opentofu,ansible "OpenTofu outputs for the Ansible inventory" << 'EOF'
Done when:
- [ ] Outputs expose hostnames, addresses and groups in a structure Ansible can consume
EOF

issue "$M2" release "Release v0.3.0 – VMs as code" << 'EOF'
Done when:
- [ ] All Phase 2 items done, docs updated
- [ ] Signed tag `v0.3.0` and GitHub release notes
EOF

# Phase 3 – Networking
issue "$M3" networking,documentation "Network plan with documentation IP ranges" << 'EOF'
Done when:
- [ ] Diagram and table of networks, bridges and roles using RFC 5737 ranges only
EOF

issue "$M3" networking,proxmox "Internal bridges: lab network and OpenStack provider network" << 'EOF'
The host has a single NIC and no VLAN-capable upstream, so segmentation uses internal
bridges behind a router VM.

Done when:
- [ ] Bridges managed as code (Ansible or OpenTofu – choice documented)
- [ ] Lab network isolated from the upstream network except through the router VM
EOF

issue "$M3" networking,security,opentofu "Router/firewall VM (e.g. OPNsense)" << 'EOF'
Done when:
- [ ] VM provisioned with OpenTofu
- [ ] Default-deny between lab and upstream, documented generic rule set
- [ ] Configuration backup approach documented
EOF

issue "$M3" release "Release v0.4.0 – Networking" << 'EOF'
Done when:
- [ ] All Phase 3 items done, docs updated
- [ ] Signed tag `v0.4.0` and GitHub release notes
EOF

# Phase 4 – Ansible baseline
issue "$M4" ansible,opentofu "Inventory generated from OpenTofu outputs" << 'EOF'
Done when:
- [ ] Inventory built from `tofu output` (script or inventory plugin), no hand-maintained host list
EOF

issue "$M4" ansible,security "Role base: users, SSH, updates, firewall, time" << 'EOF'
Done when:
- [ ] Role applies to a fresh VM and a second run reports no changes
- [ ] Defaults documented in the role README
EOF

issue "$M4" ansible,ci,optional "Molecule tests for roles" << 'EOF'
Done when:
- [ ] Molecule scenario for `base` (and `proxmox_host` where feasible)
- [ ] Decision documented whether tests run in CI
EOF

issue "$M4" release "Release v0.5.0 – Baseline configuration" << 'EOF'
Done when:
- [ ] All Phase 4 items done, docs updated
- [ ] Signed tag `v0.5.0` and GitHub release notes
EOF

# Phase 5 – OpenStack
issue "$M5" proxmox "Resource check and RAM upgrade decision" << 'EOF'
Done when:
- [ ] Current RAM/CPU/disk budget compared with the planned VMs
- [ ] Decision on a RAM upgrade recorded
EOF

issue "$M5" openstack "Verify supported guest OS and Kolla-Ansible release" << 'EOF'
Done when:
- [ ] Kolla-Ansible release and matching guest OS chosen from the official support matrix
- [ ] Versions pinned in the repository
EOF

issue "$M5" openstack,opentofu "All-in-one VM via OpenTofu" << 'EOF'
Done when:
- [ ] VM with host CPU type, nested virtualization, two NICs (management + provider network)
- [ ] Sizing documented
EOF

issue "$M5" openstack,ansible,security "Kolla-Ansible configuration: public example, private values" << 'EOF'
Done when:
- [ ] `globals.yml.example` in this repository
- [ ] Real `globals.yml` and `passwords.yml` only in the private repository, `passwords.yml` encrypted (SOPS, ADR-0004)
EOF

issue "$M5" openstack "OpenStack deployment and smoke test" << 'EOF'
Done when:
- [ ] Deployment reproducible from the playbook
- [ ] Smoke test: upload image, create network, boot instance, reach it via floating IP
EOF

issue "$M5" release "Release v0.6.0 – OpenStack" << 'EOF'
Done when:
- [ ] All Phase 5 items done, docs updated
- [ ] Signed tag `v0.6.0` and GitHub release notes
EOF

# Phase 6 – Workloads on OpenStack
issue "$M6" opentofu,openstack "OpenTofu openstack provider: project, networks, security groups, instances" << 'EOF'
Done when:
- [ ] Project, networks, security groups and instances created with OpenTofu
- [ ] Credentials via environment, `clouds.yaml` never committed
EOF

issue "$M6" ansible,openstack "Ansible configuration of OpenStack instances" << 'EOF'
Done when:
- [ ] Instances configured with the roles from phase 4
EOF

issue "$M6" monitoring "Monitoring: Prometheus, Grafana, Node Exporter" << 'EOF'
Done when:
- [ ] Metrics from Proxmox host, OpenStack and instances
- [ ] Dashboards provisioned as code
EOF

issue "$M6" openstack,optional "Optional: k3s on OpenStack instances" << 'EOF'
Done when:
- [ ] Small k3s cluster deployed as code on OpenStack instances
EOF

issue "$M6" release "Release v0.7.0 – Workloads on OpenStack" << 'EOF'
Done when:
- [ ] All Phase 6 items done, docs updated
- [ ] Signed tag `v0.7.0` and GitHub release notes
EOF

# Phase 7 – Backup & recovery
issue "$M7" backup "VM backups to an external target" << 'EOF'
Done when:
- [ ] Scheduled backups to a target outside the lab host (configured as code, target private)
- [ ] Retention documented
EOF

issue "$M7" backup,documentation "Restore test and disaster-recovery runbook" << 'EOF'
Done when:
- [ ] A restore was tested, including rebuilding the OpenStack VM
- [ ] Runbook with the tested steps
EOF

issue "$M7" ci,optional "Optional: CI runner outside the lab for scheduled runs" << 'EOF'
Done when:
- [ ] Runner outside the lab host runs scheduled checks (e.g. drift detection)
EOF

issue "$M7" release "Release v0.8.0 – Backup and recovery" << 'EOF'
Done when:
- [ ] All Phase 7 items done, docs updated
- [ ] Signed tag `v0.8.0` and GitHub release notes
EOF

# Phase 8 – Portfolio polish
issue "$M8" documentation "README: architecture diagram, quickstart, sanitized screenshots" << 'EOF'
Done when:
- [ ] Someone new understands the project within two minutes
EOF

issue "$M8" documentation,ci "Documentation site (MkDocs on GitHub Pages)" << 'EOF'
Done when:
- [ ] Docs built and published by CI
EOF

issue "$M8" ci,tooling "Renovate, badges and changelog" << 'EOF'
Done when:
- [ ] Renovate covers what Dependabot cannot (`.mise.toml`, `ansible/requirements.yml`)
- [ ] CI and license badges in the README
- [ ] Changelog generated from Conventional Commits
EOF

issue "$M8" release "Release v1.0.0" << 'EOF'
Done when:
- [ ] All phases done
- [ ] Signed tag `v1.0.0` and GitHub release notes
EOF

# Ideas (no milestone)
issue "" idea,security "Idea: secure AI in operations" << 'EOF'
Self-hosted LLM in an isolated lab network, access control, secrets handling for AI agents.
EOF

issue "" idea,tooling "Idea: reusable AI-assistant configurations for IaC repositories" << 'EOF'
E.g. a `CLAUDE.md` template and review skills for Ansible roles and OpenTofu modules.
EOF

issue "" idea,documentation "Idea: write-up \"Building a homelab with an AI pair programmer\"" << 'EOF'
Experience report: workflow, what worked, what did not, how review and safeguards were kept.
EOF

echo
if $APPLY; then
  echo "Done: $created created, $skipped already existed."
else
  echo "Dry run: $created would be created, $skipped already exist. Run with --apply to create them."
fi
