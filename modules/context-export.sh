#!/usr/bin/env bash

detect_endpoint() {
    hostname -I 2>/dev/null | awk '{print $1}' || hostname -f
}

context_show_commands() {
    local user=${1:-dockeradmin} host=${2:-$(detect_endpoint)} name=${3:-production}
    cat <<EOF
请在客户端执行：

docker context create $name --docker "host=ssh://$user@$host"
docker --context $name version
docker --context $name info

SSH 测试：ssh $user@$host docker version
EOF
}

context_export_json() {
    local output=${1:-"$PWD/docker-context.json"} user=${2:-dockeradmin} host=${3:-$(detect_endpoint)}
    printf '{\n  "context_name": "production",\n  "docker_host": "ssh://%s@%s",\n  "ssh_test": "ssh %s@%s docker version"\n}\n' \
        "$user" "$host" "$user" "$host" >"$output"
    chmod 0600 "$output"
    show_success "接入信息已导出：$output"
}

context_export_script() {
    local output=${1:-"$PWD/setup-docker-context.sh"} user=${2:-dockeradmin} host=${3:-$(detect_endpoint)}
    sed -e "s|@CONTEXT_NAME@|production|g" -e "s|@DOCKER_HOST_URI@|ssh://$user@$host|g" \
        "$TOOLKIT_ROOT/templates/context-client.sh.template" >"$output"
    chmod 0700 "$output"
    show_success "客户端脚本已生成：$output"
}

