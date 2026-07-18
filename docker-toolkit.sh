#!/usr/bin/env bash
set -Eeuo pipefail

TOOLKIT_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly TOOLKIT_ROOT
export TOOLKIT_ROOT

# shellcheck source=lib/core/bootstrap.sh
source "$TOOLKIT_ROOT/lib/core/bootstrap.sh"

toolkit_bootstrap "$@"
