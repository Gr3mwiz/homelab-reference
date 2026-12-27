#!/usr/bin/env bash
# Run the OpenStack client against the lab. Start it from the root of the
# private repository:
#
#   public/scripts/openstack-lab.sh service list
#
# Everything after the script name is passed on to the client "openstack".
#
# The APIs cannot be reached from outside the VM. The script therefore opens an
# SSH connection to the VM and sends the requests through it (SOCKS proxy). The
# login data is built in memory from globals.yml and the encrypted passwords.
# Connection and login data are gone when the script ends.
set -euo pipefail

private_dir="$PWD"
openstack_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../openstack" && pwd)"

globals_file="$private_dir/openstack/globals.yml"
passwords_file="$private_dir/secrets/kolla-passwords.sops.yaml"
vms_file="$private_dir/inventory/vms.json"

if [[ $# -eq 0 ]]; then
    echo "Usage: $0 <openstack command> [options], e.g. $0 service list" >&2
    exit 2
fi

for path in "$globals_file" "$passwords_file" "$vms_file"; do
    if [[ ! -e "$path" ]]; then
        echo "Missing: $path" >&2
        echo "Start this script from the root of the private repository, see openstack/README.md." >&2
        exit 1
    fi
done

run() {
    uv run --frozen --quiet --project "$openstack_dir" "$@"
}

# Only this user can read the files, and they exist in memory only.
umask 077
memory_dir="${XDG_RUNTIME_DIR:-/dev/shm}"
work_dir="$(mktemp -d "$memory_dir/openstack-lab.XXXXXX")"
ssh_socket="$work_dir/ssh"

cleanup() {
    if [[ -S "$ssh_socket" ]]; then
        ssh -S "$ssh_socket" -O exit lab 2> /dev/null || true
    fi
    rm -rf "${work_dir:?}"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

# The password comes through a pipe, so it never shows up in the process list.
sops decrypt --extract '["keystone_admin_password"]' "$passwords_file" |
    run python -c '
import sys, yaml

globals_file, clouds_file = sys.argv[1:]
with open(globals_file) as file:
    address = yaml.safe_load(file)["kolla_internal_vip_address"]
lab = {
    "auth": {
        "auth_url": f"http://{address}:5000",
        "username": "admin",
        "password": sys.stdin.read().rstrip("\n"),
        "project_name": "admin",
        "user_domain_name": "Default",
        "project_domain_name": "Default",
    },
    "region_name": "RegionOne",
}
with open(clouds_file, "w") as file:
    yaml.safe_dump({"clouds": {"lab": lab}}, file)
' "$globals_file" "$work_dir/clouds.yaml"

# One line each: a free local port, the options for ssh, the VM.
connection="$(run python -c '
import json, shlex, socket, sys

groups = json.load(open(sys.argv[1]))
hosts = list(groups.get("openstack", {}).get("hosts", {}))
if len(hosts) != 1:
    sys.exit(f"Expected exactly one VM in the group openstack, found {len(hosts)}.")
vm = groups["vms"]["hosts"][hosts[0]]
with socket.socket() as free:
    free.bind(("127.0.0.1", 0))
    print(free.getsockname()[1])
user, address = vm["ansible_user"], vm["ansible_host"]
print(*shlex.split(vm.get("ansible_ssh_common_args", "")), f"{user}@{address}", sep="\n")
' "$vms_file")"
mapfile -t connection <<< "$connection"
port="${connection[0]}"

# -f goes to the background, but only after login and port are ready.
ssh -f -N -M -S "$ssh_socket" -D "127.0.0.1:$port" \
    -o ExitOnForwardFailure=yes "${connection[@]:1}"

# socks5h: the VM opens the connection. Other proxy settings would get in the way.
run env -u http_proxy -u https_proxy -u HTTP_PROXY -u HTTPS_PROXY -u no_proxy -u NO_PROXY \
    ALL_PROXY="socks5h://127.0.0.1:$port" all_proxy="socks5h://127.0.0.1:$port" \
    OS_CLIENT_CONFIG_FILE="$work_dir/clouds.yaml" OS_CLOUD=lab \
    openstack "$@"
