#!/usr/bin/env bash
# Run Kolla-Ansible for the OpenStack VM with the real values of the private
# repository. Start it from the root of that repository:
#
#   public/scripts/kolla-lab.sh prechecks
#
# "install-deps" installs the pinned collections, "genpwd" creates the encrypted
# passwords once. Everything else is passed on to kolla-ansible.
#
# Kolla-Ansible only reads the passwords from an unencrypted file. The script
# therefore builds its configuration directory in memory and deletes it at the
# end. Files that Kolla-Ansible writes there are deleted as well.
set -euo pipefail

private_dir="$PWD"
openstack_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../openstack" && pwd)"

globals_file="$private_dir/openstack/globals.yml"
passwords_file="$private_dir/secrets/kolla-passwords.sops.yaml"
vms_file="$private_dir/inventory/vms.json"

if [[ $# -eq 0 ]]; then
    echo "Usage: $0 install-deps | genpwd | <kolla-ansible command> [options]" >&2
    exit 2
fi

require() {
    local path
    for path in "$@"; do
        if [[ ! -e "$path" ]]; then
            echo "Missing: $path" >&2
            echo "Start this script from the root of the private repository, see openstack/README.md." >&2
            exit 1
        fi
    done
}

# Run a program from the pinned environment of Kolla-Ansible. The private
# repository sets both variables for the playbooks in ansible/. "env" has to come
# after uv: if uv is started through mise, mise sets them again.
run() {
    uv run --frozen --quiet --project "$openstack_dir" \
        env -u ANSIBLE_INVENTORY ANSIBLE_CONFIG="$openstack_dir/ansible.cfg" "$@"
}

if [[ "$1" == "install-deps" ]]; then
    run ansible-galaxy collection install \
        -r "$openstack_dir/requirements.yml" -p "$openstack_dir/collections"
    exit
fi

# Both candidates exist in memory only. umask: only this user can read the files.
umask 077
memory_dir="${XDG_RUNTIME_DIR:-/dev/shm}"
config_dir="$(mktemp -d "$memory_dir/kolla-lab.XXXXXX")"
trap 'rm -rf "${config_dir:?}"' EXIT
# Without these two, Ctrl+C or a closed terminal could leave the directory behind.
trap 'exit 130' INT
trap 'exit 143' TERM HUP

# Where the package keeps its playbooks and examples.
share_dir="$(run python -c 'import sys; print(sys.prefix)')/share/kolla-ansible"

if [[ "$1" == "genpwd" ]]; then
    require "$private_dir/secrets"
    if [[ -e "$passwords_file" ]]; then
        echo "$passwords_file already exists. New passwords would not fit a running OpenStack." >&2
        exit 1
    fi
    cp "$share_dir/etc_examples/kolla/passwords.yml" "$config_dir/passwords.yml"
    run kolla-genpwd --passwords "$config_dir/passwords.yml"
    # First into a variable: if this fails, no half-written file is left.
    encrypted="$(sops encrypt --filename-override "$passwords_file" "$config_dir/passwords.yml")"
    printf '%s\n' "$encrypted" > "$passwords_file"
    chmod 644 "$passwords_file"
    echo "Created secrets/kolla-passwords.sops.yaml. Commit it."
    exit
fi

require "$globals_file" "$passwords_file" "$vms_file" "$openstack_dir/collections/ansible_collections"

cp "$globals_file" "$config_dir/globals.yml"
sops decrypt "$passwords_file" > "$config_dir/passwords.yml"

# vms.json says how to reach the VM. The groups come from the all-in-one example
# of the installed release, so they always match it. The example expects
# OpenStack on the control node; put the VM there instead.
# Some commands, "destroy" for example, run on every host of the inventory. So
# it holds the VM only: no other VMs, and not the control node either.
run python - "$vms_file" "$share_dir/ansible/inventory/all-in-one" "$config_dir" << 'EOF'
import json, sys

vms_file, example_file, config_dir = sys.argv[1:]
groups = json.load(open(vms_file))
hosts = list(groups.get("openstack", {}).get("hosts", {}))
if len(hosts) != 1:
    sys.exit(f"Expected exactly one VM in the group openstack, found {len(hosts)}.")
vm = hosts[0]

only_vm = {}
for name, group in groups.items():
    if vm in group["hosts"]:
        only_vm[name] = {"hosts": {vm: group["hosts"][vm]}}
with open(f"{config_dir}/vms.json", "w") as inventory:
    json.dump(only_vm, inventory)

group = ""
with open(f"{config_dir}/all-in-one", "w") as inventory:
    for line in open(example_file):
        if line.startswith("["):
            group = line.strip()
        if line.startswith("localhost"):
            line = "" if group == "[deployment]" else vm + "\n"
        inventory.write(line)
EOF

run kolla-ansible "$1" --configdir "$config_dir" \
    --inventory "$config_dir/vms.json" --inventory "$config_dir/all-in-one" "${@:2}"
