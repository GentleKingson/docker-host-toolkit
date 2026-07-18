#!/usr/bin/env bash

detect_endpoint() {
    local endpoint
    endpoint=$(hostname -I 2>/dev/null | awk '{print $1}') || true
    [[ -n $endpoint ]] || endpoint=$(hostname -f)
    printf '%s' "$endpoint"
}

context_saved_user() {
    local client=${1:-} state_dir=${TOOLKIT_STATE_DIR:-/var/lib/docker-host-toolkit}
    local state_file="" candidate count=0
    if [[ -n $client ]]; then
        [[ -r $state_dir/clients/$client.env ]] || return 1
        state_file="$state_dir/clients/$client.env"
    else
        for candidate in "$state_dir"/clients/*.env; do
            [[ -r $candidate ]] || continue
            state_file=$candidate
            count=$((count + 1))
        done
        ((count == 1)) || return 2
    fi
    [[ -n $state_file ]] || return 1
    awk -F= '$1=="user" {print $2; exit}' "$state_file"
}

resolve_context_user() {
    local explicit_user=${1:-} client=${2:-} saved_user result
    if [[ -n $explicit_user ]]; then printf '%s' "$explicit_user"; return; fi
    if saved_user=$(context_saved_user "$client"); then
        printf '%s' "$saved_user"
        return
    else
        result=$?
    fi
    if ((result == 2)); then show_error "存在多个远程客户端，请使用 --client-name 选择。"; return 4; fi
    if [[ -n $client ]]; then show_error "未找到远程客户端状态：$client"; return 4; fi
    printf 'dockeradmin'
}

validate_context_user() {
    local user=$1
    [[ $user =~ ^[a-z_][a-z0-9_-]*$ ]] || { show_error "远程用户名无效：$user"; return 4; }
}

validate_context_endpoint() {
    local host=$1 name=$2 candidate=$1
    if [[ $candidate == \[*\] ]]; then
        candidate=${candidate#\[}
        candidate=${candidate%\]}
    fi
    [[ -n $candidate && $candidate =~ ^[A-Za-z0-9._:-]+$ ]] || { show_error "远程主机格式无效：$host"; return 4; }
    [[ $name =~ ^[A-Za-z0-9._-]+$ ]] || { show_error "Context 名称无效：$name"; return 4; }
}

context_uri_host() {
    local host=$1
    if [[ $host == \[*\] ]]; then
        printf '%s' "$host"
    elif [[ $host == *:* ]]; then
        printf '[%s]' "$host"
    else
        printf '%s' "$host"
    fi
}

context_show_commands() {
    local user=${1:-} host=${2:-$(detect_endpoint)} client=${3:-} name=${4:-production} uri_host ssh_host
    user=$(resolve_context_user "$user" "$client") || return
    validate_context_user "$user" || return
    validate_context_endpoint "$host" "$name" || return
    uri_host=$(context_uri_host "$host")
    ssh_host=${host#\[}
    ssh_host=${ssh_host%\]}
    printf '请在客户端执行：\n\n'
    printf 'docker context create %q --docker %q\n' "$name" "host=ssh://$user@$uri_host"
    printf 'docker --context %q version\n' "$name"
    printf 'docker --context %q info\n\n' "$name"
    printf 'SSH 测试：ssh %q docker version\n' "$user@$ssh_host"
}

context_export_json() {
    local output=${1:-"$PWD/docker-context.json"} user=${2:-} host=${3:-$(detect_endpoint)} client=${4:-} uri_host ssh_host
    user=$(resolve_context_user "$user" "$client") || return
    validate_context_user "$user" || return
    validate_context_endpoint "$host" production || return
    uri_host=$(context_uri_host "$host")
    ssh_host=${host#\[}
    ssh_host=${ssh_host%\]}
    printf '{\n  "context_name": "production",\n  "docker_host": "ssh://%s@%s",\n  "ssh_test": "ssh %s@%s docker version"\n}\n' \
        "$user" "$uri_host" "$user" "$ssh_host" >"$output"
    chmod 0600 "$output"
    show_success "接入信息已导出：$output"
}

context_export_script() {
    local output=${1:-"$PWD/setup-docker-context.sh"} user=${2:-} host=${3:-$(detect_endpoint)} client=${4:-} uri_host
    user=$(resolve_context_user "$user" "$client") || return
    validate_context_user "$user" || return
    validate_context_endpoint "$host" production || return
    uri_host=$(context_uri_host "$host")
    sed -e "s|@CONTEXT_NAME@|production|g" -e "s|@DOCKER_HOST_URI@|ssh://$user@$uri_host|g" \
        "$TOOLKIT_ROOT/templates/context-client.sh.template" >"$output"
    chmod 0700 "$output"
    show_success "客户端脚本已生成：$output"
}
