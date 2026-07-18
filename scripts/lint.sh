#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
files=()
while IFS= read -r file; do files+=("$file"); done < <(find "$ROOT" -type f -name '*.sh' -not -path '*/.git/*' -print)
for file in "${files[@]}"; do bash -n "$file"; done
if command -v shellcheck >/dev/null 2>&1; then shellcheck -x "${files[@]}"; else printf 'shellcheck not installed; syntax checks only.\n'; fi
