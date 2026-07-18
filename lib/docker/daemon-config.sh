#!/usr/bin/env bash

validate_json_file() {
    local file=$1
    if command_exists jq; then jq empty "$file"; else python3 -m json.tool "$file" >/dev/null; fi
}

validate_docker_daemon_file() {
    local file=$1 dockerd_bin=${DOCKERD_BIN:-dockerd}
    command_exists "$dockerd_bin" || { show_error "无法找到 dockerd，不能验证 Docker 配置。"; return 4; }
    "$dockerd_bin" --validate --config-file "$file" >/dev/null
}

rollback_daemon_json() {
    if ((DAEMON_CONFIG_EXISTED == 1)); then
        cp -p "$DAEMON_CONFIG_BACKUP" "$DAEMON_CONFIG_TARGET"
    else
        rm -f "$DAEMON_CONFIG_TARGET"
    fi
}

merge_daemon_json() {
    local fragment=$1 target=${DOCKER_DAEMON_CONFIG_FILE:-/etc/docker/daemon.json}
    local temp backup="" target_source=""
    require_root
    command_exists python3 || { show_error "合并 daemon.json 需要 python3。"; return 4; }
    validate_json_file "$fragment" || { show_error "提供的配置不是有效 JSON。"; return 4; }
    install -d -m 0755 "$(dirname "$target")"
    temp=$(mktemp "${target}.tmp.XXXXXXXX")
    if [[ -f $target ]]; then
        validate_json_file "$target" || { rm -f "$temp"; show_error "现有 daemon.json 无效，未做修改。"; return 4; }
        backup=$(mktemp "${target}.bak.XXXXXXXX")
        cp -a "$target" "$backup"
    else
        printf '{}\n' >"$temp.current"
        target_source="$temp.current"
    fi
    if ! TARGET_SOURCE=${target_source:-$target} FRAGMENT=$fragment OUTPUT=$temp python3 - <<'PY'
import json, os

def merge(current, fragment):
    for key, value in fragment.items():
        if isinstance(value, dict) and isinstance(current.get(key), dict):
            merge(current[key], value)
        else:
            current[key] = value

with open(os.environ['TARGET_SOURCE']) as f: current = json.load(f)
with open(os.environ['FRAGMENT']) as f: fragment = json.load(f)
if not isinstance(current, dict) or not isinstance(fragment, dict):
    raise SystemExit('daemon configuration root must be a JSON object')
merge(current, fragment)
with open(os.environ['OUTPUT'], 'w') as f: json.dump(current, f, indent=2, sort_keys=True); f.write('\n')
PY
    then
        rm -f "$temp" "${temp}.current"
        if [[ -n $backup ]]; then rm -f "$backup"; fi
        show_error "daemon.json 必须以 JSON object 为根，且内容必须可合并。"
        return 4
    fi
    if ! validate_json_file "$temp" || ! validate_docker_daemon_file "$temp"; then
        rm -f "$temp" "${temp}.current"
        if [[ -n $backup ]]; then rm -f "$backup"; fi
        show_error "Docker 拒绝新的 daemon.json，未修改现有配置。"
        return 4
    fi
    chmod 0644 "$temp"
    mv -f "$temp" "$target"
    rm -f "$temp" "${temp}.current"
    DAEMON_CONFIG_TARGET=$target
    DAEMON_CONFIG_BACKUP=$backup
    DAEMON_CONFIG_EXISTED=0
    if [[ -n $backup ]]; then DAEMON_CONFIG_EXISTED=1; fi
    export DAEMON_CONFIG_TARGET DAEMON_CONFIG_BACKUP DAEMON_CONFIG_EXISTED
    show_success "配置已合并。${backup:+备份：$backup}"
}
