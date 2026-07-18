#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"

help=$("$ROOT/docker-toolkit.sh" --help)
grep -q -- '--action ACTION' <<<"$help"

status=$("$ROOT/docker-toolkit.sh" --action status)
grep -q 'Docker 状态' <<<"$status"
grep -q '系统' <<<"$status"

if "$ROOT/docker-toolkit.sh" --action not-real >/dev/null 2>&1; then
    printf 'unknown action unexpectedly succeeded\n' >&2
    exit 1
fi

printf 'basic tests passed\n'
