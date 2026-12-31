# shellcheck shell=bash disable=SC2034,SC2154
# Connection to the OpenStack APIs, shared by openstack-lab.sh and
# tofu-openstack.sh. Not a script of its own: the other two load it with "source".
#
# Expects private_dir (root of the private repository) and openstack_dir (the
# folder openstack/ of this one). "open_connection <login>..." takes the logins
# that are needed: "admin", "workloads" (user of that project) or both. Only their
# passwords are decrypted. Afterwards there are:
#   $clouds_file  login data (clouds.yaml), in memory only
#   $proxy_url    SOCKS proxy that leads to the OpenStack VM
# Connection and login data are gone when the calling script ends.

globals_file="$private_dir/openstack/globals.yml"
passwords_file="$private_dir/secrets/kolla-passwords.sops.yaml"
project_file="$private_dir/secrets/openstack-project.sops.yaml"
vms_file="$private_dir/inventory/vms.json"

run() {
    uv run --frozen --quiet --project "$openstack_dir" "$@"
}

cleanup() {
    if [[ -S "$ssh_socket" ]]; then
        ssh -S "$ssh_socket" -O exit lab 2> /dev/null || true
    fi
    rm -rf "${work_dir:?}"
}

open_connection() {
    local login path connection port
    local -A secret=(
        [admin]="$passwords_file"
        [workloads]="$project_file"
    )
    local -A key=(
        [admin]=keystone_admin_password
        [workloads]=TF_VAR_project_password
    )
    local -a needed=("$globals_file" "$vms_file")

    for login in "$@"; do
        needed+=("${secret[$login]}")
    done
    for path in "${needed[@]}"; do
        if [[ ! -e "$path" ]]; then
            echo "Missing: $path" >&2
            echo "Start this script from the root of the private repository, see openstack/README.md." >&2
            exit 1
        fi
    done

    # Only this user can read the files, and they exist in memory only.
    umask 077
    work_dir="$(mktemp -d "${XDG_RUNTIME_DIR:-/dev/shm}/openstack-lab.XXXXXX")"
    ssh_socket="$work_dir/ssh"
    clouds_file="$work_dir/clouds.yaml"
    trap cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM HUP

    # Passwords come through a pipe, so they never show up in the process list.
    for login in "$@"; do
        sops decrypt --extract "[\"${key[$login]}\"]" "${secret[$login]}"
        echo
    done | run python -c '
import sys, yaml

globals_file, clouds_file, *logins = sys.argv[1:]
with open(globals_file) as file:
    address = yaml.safe_load(file)["kolla_internal_vip_address"]
passwords = sys.stdin.read().split()

# In both cases, user and project have the same name.
def cloud(login, password):
    return {
        "auth": {
            "auth_url": f"http://{address}:5000",
            "username": login,
            "password": password,
            "project_name": login,
            "user_domain_name": "Default",
            "project_domain_name": "Default",
        },
        "region_name": "RegionOne",
    }

clouds = {login: cloud(login, password) for login, password in zip(logins, passwords, strict=True)}
with open(clouds_file, "w") as file:
    yaml.safe_dump({"clouds": clouds}, file)
' "$globals_file" "$clouds_file" "$@"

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

    # socks5h: the VM opens the connection.
    proxy_url="socks5h://127.0.0.1:$port"
}
