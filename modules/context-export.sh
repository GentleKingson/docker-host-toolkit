#!/usr/bin/env bash

detect_endpoint() {
    hostname -I 2>/dev/null | awk '{print $1}' || hostname -f
}

context_saved_user() {
    local client=${1:-} state_dir=${TOOLKIT_STATE_DIR:-/var/lib/docker-host-toolkit}
    local state_file=""
    if [[ -n $client ]]; then
        [[ -r $state_dir/clients/$client.env ]] || return 1
        state_file="$state_dir/clients/$client.env"
    else
        for state_file in "$state_dir"/clients/*.env; do
            [[ -r $state_file ]] && break
            state_file=""
        done
    fi
    [[ -n $state_file ]] || return 1
    awk -F= '$1=="user" {print $2; exit}' "$state_file"
}

resolve_context_user() {
    local explicit_user=${1:-} client=${2:-} saved_user
    if [[ -n $explicit_user ]]; then printf '%s' "$explicit_user"; return; fi
    if saved_user=$(context_saved_user "$client"); then printf '%s' "$saved_user"; return; fi
    if [[ -n $client ]]; then show_error "未找到远程客户端状态：$client"; return 4; fi
    printf 'dockeradmin'
}

context_show_commands() {
    local user=${1:-} host=${2:-$(detect_endpoint)} client=${3:-} name=${4:-production}
    user=$(resolve_context_user "$user" "$client") || return
    cat <<EOF
请在客户端执行：

docker context create $name --docker "host=ssh://$user@$host"
docker --context $name version
docker --context $name info

SSH 测试：ssh $user@$host docker version
EOF
}

context_export_json() {
    local output=${1:-"$PWD/docker-context.json"} user=${2:-} host=${3:-$(detect_endpoint)} client=${4:-}
    user=$(resolve_context_user "$user" "$client") || return
    printf '{\n  "context_name": "production",\n  "docker_host": "ssh://%s@%s",\n  "ssh_test": "ssh %s@%s docker version"\n}\n' \
        "$user" "$host" "$user" "$host" >"$output"
    chmod 0600 "$output"
    show_success "接入信息已导出：$output"
}

context_export_script() {
    local output=${1:-"$PWD/setup-docker-context.sh"} user=${2:-} host=${3:-$(detect_endpoint)} client=${4:-}
    user=$(resolve_context_user "$user" "$client") || return
    sed -e "s|@CONTEXT_NAME@|production|g" -e "s|@DOCKER_HOST_URI@|ssh://$user@$host|g" \
        "$TOOLKIT_ROOT/templates/context-client.sh.template" >"$output"
    chmod 0700 "$output"
    show_success "客户端脚本已生成：$output"
}
