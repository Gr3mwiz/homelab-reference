#!/usr/bin/env bash
# Run OpenTofu for what is inside OpenStack, with the real values of the private
# repository. Start it from the root of that repository:
#
#   public/scripts/tofu-openstack.sh plan
#
# The counterpart for the VMs of the Proxmox VE host is tofu-lab.sh. Secrets
# exist in memory only and are gone when the script ends. Everything after the
# script name is passed on to tofu.
set -euo pipefail

private_dir="$PWD"
scripts_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
openstack_dir="$(cd "$scripts_dir/../openstack" && pwd)"
environment_dir="$(cd "$scripts_dir/../tofu/environments/openstack" && pwd)"

state_secret_file="$private_dir/secrets/tofu-state.sops.yaml"
project_secret_file="$private_dir/secrets/openstack-project.sops.yaml"
var_file="$private_dir/tofu/openstack.tfvars"
state_dir="$private_dir/tofu/state"

if [[ $# -eq 0 ]]; then
    echo "Usage: $0 <tofu command> [options], e.g. $0 plan" >&2
    exit 2
fi

for path in "$state_secret_file" "$project_secret_file" "$var_file" "$state_dir"; do
    if [[ ! -e "$path" ]]; then
        echo "Missing: $path" >&2
        echo "Start this script from the root of the private repository, see tofu/README.md." >&2
        exit 1
    fi
done

# Assignment and export are separate, because "export x=$(...)" hides a failure.
TF_VAR_state_passphrase="$(sops decrypt --extract '["TF_VAR_state_passphrase"]' "$state_secret_file")"
TF_VAR_project_password="$(sops decrypt --extract '["TF_VAR_project_password"]' "$project_secret_file")"
export TF_VAR_state_passphrase TF_VAR_project_password

export TF_VAR_state_path="$state_dir/openstack.tfstate"

command="$1"
shift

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
open_connection

# HTTP_PROXY only: the APIs use http and go through the VM, while the image comes
# from the internet over https and does not need the detour.
env -u http_proxy -u no_proxy -u NO_PROXY HTTP_PROXY="$proxy_url" \
    OS_CLIENT_CONFIG_FILE="$clouds_file" OS_CLOUD=lab \
    tofu -chdir="$environment_dir" "$command" "-var-file=$var_file" "$@"
