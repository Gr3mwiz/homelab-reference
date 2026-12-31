#!/usr/bin/env bash
# Run the OpenStack client against the lab. Start it from the root of the
# private repository:
#
#   public/scripts/openstack-lab.sh service list
#
# Everything after the script name is passed on to the client "openstack". It
# logs in as administrator; as the user of the project "workloads" with
#
#   public/scripts/openstack-lab.sh --os-cloud workloads server list
#
# The APIs cannot be reached from outside the VM. The requests therefore go
# through an SSH connection to the VM (SOCKS proxy), see lib/openstack-connection.sh.
set -euo pipefail

private_dir="$PWD"
scripts_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
openstack_dir="$(cd "$scripts_dir/../openstack" && pwd)"

if [[ $# -eq 0 ]]; then
    echo "Usage: $0 <openstack command> [options], e.g. $0 service list" >&2
    exit 2
fi

# shellcheck source=scripts/lib/openstack-connection.sh
source "$scripts_dir/lib/openstack-connection.sh"

logins=(admin)
# The project user exists only after the first "apply" of tofu/environments/openstack.
if [[ -e "$project_file" ]]; then
    logins+=(workloads)
fi
open_connection "${logins[@]}"

# Other proxy settings would get in the way.
run env -u http_proxy -u https_proxy -u HTTP_PROXY -u HTTPS_PROXY -u no_proxy -u NO_PROXY \
    ALL_PROXY="$proxy_url" all_proxy="$proxy_url" \
    OS_CLIENT_CONFIG_FILE="$clouds_file" OS_CLOUD=admin \
    openstack "$@"
