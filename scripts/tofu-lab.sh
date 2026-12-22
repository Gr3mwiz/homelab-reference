#!/usr/bin/env bash
# Run OpenTofu for the lab environment with the real values of the private
# repository. Start it from the root of that repository:
#
#   public/scripts/tofu-lab.sh plan
#
# Secrets are decrypted into environment variables of this process only and are
# gone when it ends. Everything after the script name is passed on to tofu.
set -euo pipefail

private_dir="$PWD"
environment_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../tofu/environments/lab" && pwd)"

token_file="$private_dir/secrets/proxmox-api-token.sops.yaml"
state_secret_file="$private_dir/secrets/tofu-state.sops.yaml"
var_file="$private_dir/tofu/lab.tfvars"
ca_dir="$private_dir/tofu/ca"
state_dir="$private_dir/tofu/state"

if [[ $# -eq 0 ]]; then
    echo "Usage: $0 <tofu command> [options], e.g. $0 plan" >&2
    exit 2
fi

for path in "$token_file" "$state_secret_file" "$var_file" "$ca_dir" "$state_dir"; do
    if [[ ! -e "$path" ]]; then
        echo "Missing: $path" >&2
        echo "Start this script from the root of the private repository, see tofu/README.md." >&2
        exit 1
    fi
done

# Assignment and export are separate, because "export x=$(...)" hides a failure.
PROXMOX_VE_API_TOKEN="$(sops decrypt --extract '["PROXMOX_VE_API_TOKEN"]' "$token_file")"
TF_VAR_state_passphrase="$(sops decrypt --extract '["TF_VAR_state_passphrase"]' "$state_secret_file")"
export PROXMOX_VE_API_TOKEN TF_VAR_state_passphrase

export TF_VAR_state_path="$state_dir/lab.tfstate"
# Trust the CA of the Proxmox VE host in addition to the CAs of the system.
export SSL_CERT_DIR="$ca_dir"

command="$1"
shift

# Only these commands accept a variable file.
case "$command" in
    plan | apply | destroy | refresh | import | console)
        set -- "-var-file=$var_file" "$@"
        ;;
esac

exec tofu -chdir="$environment_dir" "$command" "$@"
