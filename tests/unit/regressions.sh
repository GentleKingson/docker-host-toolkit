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
DOCKER_RPM_REPO_FILE="$TEST_TMP/docker-ce.repo"
dnf() {
    printf '%s\n' "$*" >>"$COMMAND_LOG"
    if [[ ${1:-} == config-manager && ${2:-} == addrepo && ${3:-} == --help ]]; then
        ((DNF5_AVAILABLE == 1))
        return
    fi
    if [[ $* == *"--from-repofile"* ]]; then printf '[docker-ce-stable]\n' >"$DOCKER_RPM_REPO_FILE"; fi
}

DNF5_AVAILABLE=1
ensure_rpm_repository dnf https://example.invalid/fedora.repo
ensure_rpm_repository dnf https://example.invalid/fedora.repo
grep -Fxq 'config-manager addrepo --from-repofile https://example.invalid/fedora.repo --overwrite' "$COMMAND_LOG" || fail "DNF5 repository command"
[[ $(grep -Fc -- '--from-repofile' "$COMMAND_LOG") -eq 1 ]] || fail "DNF5 repository is not idempotent"

: >"$COMMAND_LOG"
rm -f "$DOCKER_RPM_REPO_FILE"
DNF5_AVAILABLE=0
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
auth_a="$TEST_TMP/alice.authorized_keys"
printf 'ssh-ed25519 unrelated unrelated-key\n' >"$auth_a"
managed_key_upsert "$auth_a" alice macbook 'ssh-ed25519 KEY_A old'
managed_key_upsert "$auth_a" alice macbook 'ssh-ed25519 KEY_B new'
grep -Fq 'KEY_B new # docker-host-toolkit:macbook' "$auth_a" || fail "rotated key missing"
if grep -Fq 'KEY_A old' "$auth_a"; then fail "old key survived rotation"; fi
[[ $(grep -Fc '# docker-host-toolkit:macbook' "$auth_a") -eq 1 ]] || fail "duplicate client markers"

auth_b="$TEST_TMP/deploy.authorized_keys"
printf 'ssh-ed25519 KEY_C a # docker-host-toolkit:workstation\n' >>"$auth_a"
printf 'ssh-ed25519 KEY_D b # docker-host-toolkit:server\n' >"$auth_b"
mkdir -p "$REMOTE_STATE_DIR/clients"
printf 'client=macbook\nuser=alice\n' >"$REMOTE_STATE_DIR/clients/macbook.env"
printf 'client=workstation\nuser=alice\n' >"$REMOTE_STATE_DIR/clients/workstation.env"
printf 'client=server\nuser=deploy\n' >"$REMOTE_STATE_DIR/clients/server.env"
printf 'enabled=1\n' >"$REMOTE_STATE_DIR/remote.env"

require_root() { :; }
confirm_destructive_action() { return 0; }
show_success() { :; }
show_info() { :; }
show_error() { printf '%s\n' "$*" >&2; }
remote_authorized_keys_path() {
    case "$1" in alice) printf '%s' "$auth_a" ;; deploy) printf '%s' "$auth_b" ;; *) return 1 ;; esac
}

remote_disable
if grep -Fq '# docker-host-toolkit:' "$auth_a" "$auth_b"; then fail "managed keys survived disable"; fi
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
    if [[ ${1:-} == -nG ]]; then printf 'alice\n'; else return 0; fi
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

# shellcheck source=lib/docker/daemon-config.sh
source "$ROOT/lib/docker/daemon-config.sh"
command_exists() { command -v "$1" >/dev/null 2>&1; }
DOCKER_DAEMON_CONFIG_FILE="$TEST_TMP/docker/daemon.json"
fragment_one="$TEST_TMP/one.json"
fragment_two="$TEST_TMP/two.json"
printf '{"live-restore": true}\n' >"$fragment_one"
printf '{"ipv6": true}\n' >"$fragment_two"
target_source="$TEST_TMP/deleted-source.json"
merge_daemon_json "$fragment_one"
merge_daemon_json "$fragment_two"
python3 - "$DOCKER_DAEMON_CONFIG_FILE" <<'PY'
import json, sys
with open(sys.argv[1]) as f:
    config = json.load(f)
assert config == {"ipv6": True, "live-restore": True}
PY

# shellcheck source=modules/cleanup.sh
source "$ROOT/modules/cleanup.sh"
DOCKER_LOG="$TEST_TMP/docker.log"
docker() { printf '%s\n' "$*" >>"$DOCKER_LOG"; }
confirm_destructive_action() { return 0; }
TOOLKIT_ASSUME_YES=1
cleanup_docker
grep -Fxq 'system prune -a --volumes --force' "$DOCKER_LOG" || fail "cleanup force flag"

printf 'regression tests passed\n'
