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
dnf() {
    printf '%s\n' "$*" >>"$COMMAND_LOG"
    if [[ ${1:-} == config-manager && ${2:-} == addrepo && ${3:-} == --help ]]; then
        ((DNF5_AVAILABLE == 1))
        return
    fi
}

DNF5_AVAILABLE=1
configure_rpm_repository dnf https://example.invalid/fedora.repo
grep -Fxq 'config-manager addrepo --from-repofile https://example.invalid/fedora.repo' "$COMMAND_LOG" || fail "DNF5 repository command"

: >"$COMMAND_LOG"
DNF5_AVAILABLE=0
configure_rpm_repository dnf https://example.invalid/rhel.repo
grep -Fxq 'install -y dnf-plugins-core' "$COMMAND_LOG" || fail "DNF4 plugin install"
grep -Fxq 'config-manager --add-repo https://example.invalid/rhel.repo' "$COMMAND_LOG" || fail "DNF4 repository command"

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

