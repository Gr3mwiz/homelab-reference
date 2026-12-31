#!/usr/bin/env bash
# Run OpenTofu for what is inside OpenStack, with the real values of the private
# repository. Start it from the root of that repository:
#
#   public/scripts/tofu-openstack.sh openstack plan
#   public/scripts/tofu-openstack.sh workloads plan
#
# The first word is the environment, a folder in tofu/environments:
#   openstack  what the administrator provides, login as "admin"
#   workloads  networks and instances, login as the user of the project
#
# The counterpart for the VMs of the Proxmox VE host is tofu-lab.sh. Secrets
# exist in memory only and are gone when the script ends. Everything after the
# environment is passed on to tofu.
#
# After "apply" and "destroy" of the workloads, the script also writes
# inventory/instances.json, the list of instances for Ansible.
set -euo pipefail

private_dir="$PWD"
scripts_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
openstack_dir="$(cd "$scripts_dir/../openstack" && pwd)"

usage() {
    echo "Usage: $0 openstack|workloads <tofu command> [options], e.g. $0 workloads plan" >&2
    exit 2
}

[[ $# -ge 2 ]] || usage
environment="$1"
command="$2"
shift 2

case "$environment" in
    openstack) user="admin" ;;
    workloads) user="workloads" ;;
    *) usage ;;
esac

environment_dir="$(cd "$scripts_dir/../tofu/environments/$environment" && pwd)"
state_secret_file="$private_dir/secrets/tofu-state.sops.yaml"
project_secret_file="$private_dir/secrets/openstack-project.sops.yaml"
var_file="$private_dir/tofu/$environment.tfvars"
state_dir="$private_dir/tofu/state"
inventory_dir="$private_dir/inventory"

for path in "$state_secret_file" "$project_secret_file" "$var_file" "$state_dir" "$inventory_dir"; do
    if [[ ! -e "$path" ]]; then
        echo "Missing: $path" >&2
        echo "Start this script from the root of the private repository, see tofu/README.md." >&2
        exit 1
    fi
done

# Assignment and export are separate, because "export x=$(...)" hides a failure.
TF_VAR_state_passphrase="$(sops decrypt --extract '["TF_VAR_state_passphrase"]' "$state_secret_file")"
export TF_VAR_state_passphrase
export TF_VAR_state_path="$state_dir/$environment.tfstate"

# Only the administrator sets this password, see project.tf.
if [[ "$environment" == openstack ]]; then
    TF_VAR_project_password="$(sops decrypt --extract '["TF_VAR_project_password"]' "$project_secret_file")"
    export TF_VAR_project_password
fi

# Only these commands talk to OpenStack, and only they accept a variable file.
case "$command" in
    plan | apply | destroy | refresh | import | console) ;;
    *)
        tofu -chdir="$environment_dir" "$command" "$@"
        exit
        ;;
esac

# shellcheck source=scripts/lib/openstack-connection.sh
source "$scripts_dir/lib/openstack-connection.sh"
open_connection "$user"

# HTTP_PROXY only: the APIs use http and go through the VM, while the image comes
# from the internet over https and does not need the detour.
env -u http_proxy -u no_proxy -u NO_PROXY HTTP_PROXY="$proxy_url" \
    OS_CLIENT_CONFIG_FILE="$clouds_file" OS_CLOUD="$user" \
    tofu -chdir="$environment_dir" "$command" "-var-file=$var_file" "$@"

# Only these commands change the instances, so only they renew the inventory.
case "$environment $command" in
    "workloads apply" | "workloads destroy") ;;
    *) exit 0 ;;
esac

inventory_file="$inventory_dir/instances.json"
outputs="$(tofu -chdir="$environment_dir" output -json)"

if [[ "$outputs" == "{}" ]]; then
    # Nothing is left after a complete "destroy", not even the outputs.
    rm -f "$inventory_file"
    echo "Removed inventory/instances.json: there are no instances."
else
    # First into a variable: if this fails, the old file stays as it is.
    inventory="$(tofu -chdir="$environment_dir" output -json ansible_inventory)"
    printf '%s\n' "$inventory" > "$inventory_file"
    echo "Updated inventory/instances.json. Commit it together with the state."
fi
