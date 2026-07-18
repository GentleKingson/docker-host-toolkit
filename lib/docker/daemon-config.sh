#!/usr/bin/env bash

validate_json_file() {
    local file=$1
    if command_exists jq; then jq empty "$file"; else python3 -m json.tool "$file" >/dev/null; fi
}

merge_daemon_json() {
    local fragment=$1 target=${DOCKER_DAEMON_CONFIG_FILE:-/etc/docker/daemon.json}
    local temp backup="" target_source=""
    require_root
    command_exists python3 || { show_error "合并 daemon.json 需要 python3。"; return 4; }
    validate_json_file "$fragment" || { show_error "提供的配置不是有效 JSON。"; return 4; }
    install -d -m 0755 "$(dirname "$target")"
    temp=$(mktemp)
    if [[ -f $target ]]; then
        validate_json_file "$target" || { rm -f "$temp"; show_error "现有 daemon.json 无效，未做修改。"; return 4; }
        backup="${target}.bak.$(date +%Y%m%d%H%M%S)"
        cp -a "$target" "$backup"
    else
        printf '{}\n' >"$temp.current"
        target_source="$temp.current"
    fi
    TARGET_SOURCE=${target_source:-$target} FRAGMENT=$fragment OUTPUT=$temp python3 - <<'PY'
import json, os
with open(os.environ['TARGET_SOURCE']) as f: current = json.load(f)
with open(os.environ['FRAGMENT']) as f: fragment = json.load(f)
current.update(fragment)
with open(os.environ['OUTPUT'], 'w') as f: json.dump(current, f, indent=2, sort_keys=True); f.write('\n')
PY
    validate_json_file "$temp"
    install -m 0644 "$temp" "$target"
    rm -f "$temp" "${temp}.current"
    show_success "配置已合并。${backup:+备份：$backup}"
}
