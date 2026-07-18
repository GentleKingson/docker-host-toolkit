#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
TEST_TMP=$(mktemp -d)
trap 'rm -rf "$TEST_TMP"' EXIT

fail() {
    printf 'regression test failed: %s\n' "$1" >&2
    exit 1
}

TOOLKIT_ROOT=$ROOT
export TOOLKIT_ROOT

# shellcheck source=lib/docker/engine.sh
source "$ROOT/lib/docker/engine.sh"

[[ $(docker_rpm_repository_url fedora) == https://download.docker.com/linux/fedora/docker-ce.repo ]] || fail "Fedora repository"
[[ $(docker_rpm_repository_url rhel) == https://download.docker.com/linux/rhel/docker-ce.repo ]] || fail "RHEL repository"
[[ $(docker_rpm_repository_url centos) == https://download.docker.com/linux/centos/docker-ce.repo ]] || fail "CentOS repository"

COMMAND_LOG="$TEST_TMP/dnf.log"
DNF5_AVAILABLE=0
DNF_MAJOR=5
DOCKER_RPM_REPO_FILE="$TEST_TMP/docker-ce.repo"
dnf() {
    printf '%s\n' "$*" >>"$COMMAND_LOG"
    if [[ ${1:-} == --version ]]; then
        if ((DNF_MAJOR == 5)); then printf 'dnf5 version 5.2.0\n'; else printf '4.21.0\n'; fi
        return
    fi
    if [[ ${1:-} == config-manager && ${2:-} == addrepo && ${3:-} == --help ]]; then
        ((DNF5_AVAILABLE == 1))
        return
    fi
    if [[ ${1:-} == install && $* == *dnf5-plugins* ]]; then DNF5_AVAILABLE=1; fi
    if [[ $* == *"--from-repofile"* ]]; then printf '[docker-ce-stable]\n' >"$DOCKER_RPM_REPO_FILE"; fi
}

DNF5_AVAILABLE=1
ensure_rpm_repository dnf https://example.invalid/fedora.repo
ensure_rpm_repository dnf https://example.invalid/fedora.repo
grep -Fxq 'config-manager addrepo --from-repofile=https://example.invalid/fedora.repo --overwrite' "$COMMAND_LOG" || fail "DNF5 repository command"
[[ $(grep -Fc -- '--from-repofile' "$COMMAND_LOG") -eq 1 ]] || fail "DNF5 repository is not idempotent"

: >"$COMMAND_LOG"
rm -f "$DOCKER_RPM_REPO_FILE"
DNF5_AVAILABLE=0
ensure_rpm_repository dnf https://example.invalid/fedora.repo
grep -Fxq 'install -y dnf5-plugins' "$COMMAND_LOG" || fail "missing DNF5 plugin install"
grep -Fxq 'config-manager addrepo --from-repofile=https://example.invalid/fedora.repo --overwrite' "$COMMAND_LOG" || fail "DNF5 command after plugin install"

: >"$COMMAND_LOG"
rm -f "$DOCKER_RPM_REPO_FILE"
DNF_MAJOR=4
ensure_rpm_repository dnf https://example.invalid/rhel.repo
grep -Fxq 'install -y dnf-plugins-core' "$COMMAND_LOG" || fail "DNF4 plugin install"
grep -Fxq 'config-manager --add-repo https://example.invalid/rhel.repo' "$COMMAND_LOG" || fail "DNF4 repository command"

APT_LOG="$TEST_TMP/apt.log"
DOCKER_APT_SOURCE_FILE="$TEST_TMP/apt/docker.list"
DOCKER_APT_KEY_FILE="$TEST_TMP/apt/docker.asc"
DOCKER_DIST_CODENAME=noble
PLATFORM_ID=ubuntu
package_install() { printf 'package_install %s\n' "$*" >>"$APT_LOG"; }
curl() {
    local output="" previous=""
    for argument in "$@"; do
        [[ $previous == -o ]] && output=$argument
        previous=$argument
    done
    printf 'key\n' >"$output"
    printf 'curl\n' >>"$APT_LOG"
}
dpkg() { printf 'amd64'; }
ensure_apt_repository
ensure_apt_repository
grep -Fq 'https://download.docker.com/linux/ubuntu noble stable' "$DOCKER_APT_SOURCE_FILE" || fail "Ubuntu repository"
[[ $(grep -Fxc curl "$APT_LOG") -eq 1 ]] || fail "APT repository is not idempotent"

PLATFORM_ID=debian
DOCKER_DIST_CODENAME=bookworm
DOCKER_APT_SOURCE_FILE="$TEST_TMP/apt-debian/docker.list"
DOCKER_APT_KEY_FILE="$TEST_TMP/apt-debian/docker.asc"
ensure_apt_repository
grep -Fq 'https://download.docker.com/linux/debian bookworm stable' "$DOCKER_APT_SOURCE_FILE" || fail "Debian repository"

dpkg-query() {
    case "$*" in *docker.io*|*docker-compose-v2*|*containerd*) printf 'ii ' ;; *) return 1 ;; esac
}
conflicts=$(detect_conflicting_packages)
grep -Fxq docker.io <<<"$conflicts" || fail "docker.io conflict detection"
grep -Fxq docker-compose-v2 <<<"$conflicts" || fail "docker-compose-v2 conflict detection"
grep -Fxq containerd <<<"$conflicts" || fail "containerd conflict detection"

# shellcheck source=modules/install.sh
source "$ROOT/modules/install.sh"
REMOVAL_LOG="$TEST_TMP/removal.log"
detect_conflicting_packages() { printf '%s\n' docker.io containerd; }
remove_conflicting_packages() { printf '%s\n' "$*" >"$REMOVAL_LOG"; }
show_warning() { :; }
show_error() { :; }
REMOVE_CONFLICTING_PACKAGES=0
TOOLKIT_ASSUME_YES=1
if prepare_docker_install; then fail "non-interactive conflict removal lacked opt-in"; fi
REMOVE_CONFLICTING_PACKAGES=1
prepare_docker_install
grep -Fxq 'docker.io containerd' "$REMOVAL_LOG" || fail "conflict removal not connected to install"
source "$ROOT/lib/docker/engine.sh"

PLATFORM_ID=fedora
rpm() { [[ $* == *podman-docker* || $* == *runc* ]]; }
rpm_conflicts=$(detect_conflicting_packages)
grep -Fxq podman-docker <<<"$rpm_conflicts" || fail "RPM podman conflict detection"
grep -Fxq runc <<<"$rpm_conflicts" || fail "RPM runc conflict detection"

: >"$COMMAND_LOG"
update_docker_packages
grep -Fq 'upgrade -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin' "$COMMAND_LOG" || fail "RPM update command"
if grep -Fq config-manager "$COMMAND_LOG"; then fail "update reconfigured repository"; fi

TOOLKIT_STATE_DIR="$TEST_TMP/state"
export TOOLKIT_STATE_DIR
# shellcheck source=modules/remote.sh
source "$ROOT/modules/remote.sh"

chown() { :; }
id() {
    if [[ ${1:-} == -gn ]]; then printf 'staff\n'; else command id "$@"; fi
}
auth_a="$TEST_TMP/alice.authorized_keys"
printf 'ssh-ed25519 unrelated unrelated-key\n' >"$auth_a"
managed_key_upsert "$auth_a" alice macbook 'ssh-ed25519 KEY_A old'
managed_key_upsert "$auth_a" alice macbook 'ssh-ed25519 KEY_B new'
grep -Fq 'KEY_B new # docker-host-toolkit:macbook' "$auth_a" || fail "rotated key missing"
if grep -Fq 'KEY_A old' "$auth_a"; then fail "old key survived rotation"; fi
[[ $(grep -Fc '# docker-host-toolkit:macbook' "$auth_a") -eq 1 ]] || fail "duplicate client markers"

auth_b="$TEST_TMP/deploy.authorized_keys"
auth_c="$TEST_TMP/tooluser.authorized_keys"
printf 'ssh-ed25519 KEY_C a # docker-host-toolkit:workstation\n' >>"$auth_a"
printf 'ssh-ed25519 KEY_D b # docker-host-toolkit:server\n' >"$auth_b"
printf 'ssh-ed25519 KEY_E c # docker-host-toolkit:tool-client\n' >"$auth_c"
mkdir -p "$REMOTE_STATE_DIR/clients"
printf 'client=macbook\nuser=alice\ncreated_by_toolkit=0\ndocker_group_added_by_toolkit=1\n' >"$REMOTE_STATE_DIR/clients/macbook.env"
printf 'client=workstation\nuser=alice\ncreated_by_toolkit=0\ndocker_group_added_by_toolkit=1\n' >"$REMOTE_STATE_DIR/clients/workstation.env"
printf 'client=server\nuser=deploy\ncreated_by_toolkit=0\ndocker_group_added_by_toolkit=0\n' >"$REMOTE_STATE_DIR/clients/server.env"
printf 'client=tool-client\nuser=tooluser\ncreated_by_toolkit=1\ndocker_group_added_by_toolkit=1\n' >"$REMOTE_STATE_DIR/clients/tool-client.env"
printf 'enabled=1\n' >"$REMOTE_STATE_DIR/remote.env"

require_root() { :; }
confirm_destructive_action() { return 0; }
show_success() { :; }
show_info() { :; }
show_error() { printf '%s\n' "$*" >&2; }
show_warning() { :; }
DELETE_TOOLKIT_REMOTE_USERS=0
gpasswd() { printf '%s\n' "$*" >>"$TEST_TMP/disable-gpasswd.log"; }
usermod() { printf '%s\n' "$*" >>"$TEST_TMP/disable-usermod.log"; }
remote_authorized_keys_path() {
    case "$1" in
        alice) printf '%s' "$auth_a" ;;
        deploy) printf '%s' "$auth_b" ;;
        tooluser) printf '%s' "$auth_c" ;;
        *) return 1 ;;
    esac
}

remote_disable
if grep -Fq '# docker-host-toolkit:' "$auth_a" "$auth_b" "$auth_c"; then fail "managed keys survived disable"; fi
grep -Fxq -- '-d alice docker' "$TEST_TMP/disable-gpasswd.log" || fail "tool-added docker group was not revoked"
grep -Fxq -- '-d tooluser docker' "$TEST_TMP/disable-gpasswd.log" || fail "locked toolkit user retained docker group"
if grep -Fq deploy "$TEST_TMP/disable-gpasswd.log"; then fail "pre-existing docker group was revoked"; fi
grep -Fxq -- '-L tooluser' "$TEST_TMP/disable-usermod.log" || fail "tool-created user was not locked"
[[ ! -e $REMOTE_STATE_DIR/clients && ! -e $REMOTE_STATE_DIR/remote.env ]] || fail "remote state survived disable"

rollback_home="$TEST_TMP/rollback-home"
mkdir -p "$rollback_home/.ssh" "$REMOTE_STATE_DIR/clients"
rollback_auth="$rollback_home/.ssh/authorized_keys"
printf 'ssh-ed25519 ORIGINAL existing\n' >"$rollback_auth"
printf 'client=rollback\nuser=alice\nfingerprint=OLD\n' >"$REMOTE_STATE_DIR/clients/rollback.env"
printf 'enabled=1\n' >"$REMOTE_STATE_DIR/remote.env"
cp "$rollback_auth" "$TEST_TMP/auth.expected"
cp "$REMOTE_STATE_DIR/clients/rollback.env" "$TEST_TMP/state.expected"
ssh-keygen -q -t ed25519 -N '' -f "$TEST_TMP/rollback-key"

getent() {
    case "$1:$2" in
        group:docker) printf 'docker:x:999:\n' ;;
        passwd:alice) printf 'alice:x:1000:1000::%s:/bin/bash\n' "$rollback_home" ;;
        *) return 1 ;;
    esac
}
id() {
    case "${1:-}" in -nG) printf 'alice\n' ;; -gn) printf 'staff\n' ;; *) return 0 ;; esac
}
usermod() { return 0; }
gpasswd() { printf '%s\n' "$*" >"$TEST_TMP/gpasswd.log"; }
install() {
    local destination="" argument
    for argument in "$@"; do destination=$argument; done
    if [[ ${1:-} == -d ]]; then mkdir -p "$destination"; else command install "$@"; fi
}
sshd() { [[ ${1:-} == -t ]]; }
systemctl() {
    [[ ${1:-} == is-active ]] && return 0
    [[ ${1:-} == reload ]] && return 1
    return 1
}
command_exists() { [[ $1 == sshd ]]; }
log_event() { :; }
context_show_commands() { :; }
remote_authorized_keys_path() { printf '%s' "$rollback_auth"; }

if remote_enable alice "$TEST_TMP/rollback-key.pub" rollback 2>"$TEST_TMP/remote-error.log"; then
    fail "remote enable unexpectedly succeeded after reload failure"
fi
cmp -s "$rollback_auth" "$TEST_TMP/auth.expected" || fail "authorized_keys rollback"
cmp -s "$REMOTE_STATE_DIR/clients/rollback.env" "$TEST_TMP/state.expected" || fail "client state rollback"
grep -Fxq -- '-d alice docker' "$TEST_TMP/gpasswd.log" || fail "docker group rollback"
unset -f install

# shellcheck source=modules/context-export.sh
source "$ROOT/modules/context-export.sh"
printf 'client=deploy-client\nuser=deploy\n' >"$REMOTE_STATE_DIR/clients/deploy-client.env"
context_output=$(context_show_commands '' host.example deploy-client)
grep -Fq 'ssh://deploy@host.example' <<<"$context_output" || fail "saved context user"
ipv6_context_output=$(context_show_commands deploy '2001:db8::1' deploy-client)
grep -Fq 'ssh://deploy@\[2001:db8::1\]' <<<"$ipv6_context_output" || fail "IPv6 context URI brackets"
if context_show_commands 'deploy;echo unsafe' host.example 2>"$TEST_TMP/context-user-error.log"; then
    fail "unsafe context user was accepted"
fi
if context_show_commands '' host.example 2>"$TEST_TMP/context-error.log"; then
    fail "multiple clients did not require explicit selection"
fi
context_cli=$("$ROOT/docker-toolkit.sh" --action context-export --client-name deploy-client --remote-host host.example --context-name production-deploy)
grep -Fq 'docker context create production-deploy' <<<"$context_cli" || fail "context name option"
grep -Fq 'ssh://deploy@host.example' <<<"$context_cli" || fail "remote host option"

# shellcheck source=lib/docker/daemon-config.sh
source "$ROOT/lib/docker/daemon-config.sh"
command_exists() { command -v "$1" >/dev/null 2>&1; }
test_dockerd() {
    local config="" previous="" argument
    for argument in "$@"; do
        [[ $previous == --config-file ]] && config=$argument
        previous=$argument
    done
    [[ -n $config ]] || return 1
    ! grep -Fq unknown-option "$config"
}
DOCKERD_BIN=test_dockerd
DOCKER_DAEMON_CONFIG_FILE="$TEST_TMP/docker/daemon.json"
fragment_one="$TEST_TMP/one.json"
fragment_two="$TEST_TMP/two.json"
printf '{"live-restore": true, "log-opts": {"max-size": "10m", "labels": "old"}}\n' >"$fragment_one"
printf '{"ipv6": true, "log-opts": {"max-file": "3"}}\n' >"$fragment_two"
target_source="$TEST_TMP/deleted-source.json"
merge_daemon_json "$fragment_one"
merge_daemon_json "$fragment_two"
python3 - "$DOCKER_DAEMON_CONFIG_FILE" <<'PY'
import json, sys
with open(sys.argv[1]) as f:
    config = json.load(f)
assert config["ipv6"] is True
assert config["live-restore"] is True
assert config["log-opts"] == {"labels": "old", "max-file": "3", "max-size": "10m"}
PY

cp "$DOCKER_DAEMON_CONFIG_FILE" "$TEST_TMP/daemon.expected"
invalid_fragment="$TEST_TMP/invalid.json"
printf '{"unknown-option": true}\n' >"$invalid_fragment"
if merge_daemon_json "$invalid_fragment" 2>"$TEST_TMP/daemon-error.log"; then
    fail "semantic daemon validation unexpectedly succeeded"
fi
cmp -s "$DOCKER_DAEMON_CONFIG_FILE" "$TEST_TMP/daemon.expected" || fail "invalid daemon config modified target"

restart_fragment="$TEST_TMP/restart.json"
printf '{"debug": true}\n' >"$restart_fragment"
merge_daemon_json "$restart_fragment"
# shellcheck source=modules/configure.sh
source "$ROOT/modules/configure.sh"
RESTART_COUNT=0
systemctl() {
    if [[ ${1:-} == restart && ${2:-} == docker ]]; then
        RESTART_COUNT=$((RESTART_COUNT + 1))
        ((RESTART_COUNT >= 2))
        return
    fi
    return 1
}
if restart_docker_after_config 2>"$TEST_TMP/restart-error.log"; then
    fail "restart rollback should report rejected configuration"
fi
cmp -s "$DOCKER_DAEMON_CONFIG_FILE" "$TEST_TMP/daemon.expected" || fail "restart failure did not restore daemon config"
[[ $RESTART_COUNT -eq 2 ]] || fail "Docker service was not restarted after rollback"

# shellcheck source=modules/cleanup.sh
source "$ROOT/modules/cleanup.sh"
DOCKER_LOG="$TEST_TMP/docker.log"
docker() { printf '%s\n' "$*" >>"$DOCKER_LOG"; }
confirm_destructive_action() { return 0; }
TOOLKIT_ASSUME_YES=1
cleanup_docker
grep -Fxq 'system prune -a --volumes --force' "$DOCKER_LOG" || fail "cleanup force flag"

printf 'regression tests passed\n'
