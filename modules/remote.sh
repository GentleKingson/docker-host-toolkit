#!/usr/bin/env bash

readonly REMOTE_STATE_DIR=${TOOLKIT_STATE_DIR:-/var/lib/docker-host-toolkit}

validate_public_key() {
    local file=$1
    [[ -r $file ]] || { show_error "无法读取公钥文件：$file"; return 4; }
    ssh-keygen -l -f "$file" >/dev/null 2>&1 || { show_error "SSH 公钥无效：$file"; return 4; }
    [[ $(wc -l <"$file") -eq 1 ]] || { show_error "公钥文件必须只包含一个密钥。"; return 4; }
}

remote_enable() {
    require_root
    local user=$1 key_file=$2 client=${3:-client}
    [[ $user =~ ^[a-z_][a-z0-9_-]*$ ]] || { show_error "远程用户名无效。"; return 4; }
    [[ $client =~ ^[A-Za-z0-9._-]+$ ]] || { show_error "客户端名称无效。"; return 4; }
    [[ -n $key_file ]] || { show_error "必须通过 --public-key-file 指定 SSH 公钥。"; return 4; }
    validate_public_key "$key_file"
    getent group docker >/dev/null || { show_error "docker 组不存在，请先安装 Docker。"; return 4; }
    systemctl is-active --quiet docker || { show_error "Docker 服务未运行。"; return 4; }
    command_exists sshd || { show_error "OpenSSH Server 未安装。"; return 4; }

    local fingerprint key home auth marker="# docker-host-toolkit:${client}"
    fingerprint=$(ssh-keygen -lf "$key_file" | awk '{print $2}')
    key=$(<"$key_file")
    if ! id "$user" >/dev/null 2>&1; then useradd --create-home --shell /bin/bash "$user"; fi
    usermod -aG docker "$user"
    home=$(getent passwd "$user" | cut -d: -f6)
    install -d -m 0700 -o "$user" -g "$user" "$home/.ssh"
    auth="$home/.ssh/authorized_keys"
    touch "$auth"; chown "$user:$user" "$auth"; chmod 0600 "$auth"
    grep -Fq "$marker" "$auth" || printf '%s %s\n' "$key" "$marker" >>"$auth"
    install -d -m 0750 "$REMOTE_STATE_DIR/clients"
    printf 'client=%s\nuser=%s\nfingerprint=%s\nadded_at=%s\nstatus=active\n' \
        "$client" "$user" "$fingerprint" "$(date -Is)" >"$REMOTE_STATE_DIR/clients/$client.env"
    printf 'remote_user=%s\n' "$user" >"$REMOTE_STATE_DIR/remote.env"
    sshd -t
    systemctl reload sshd 2>/dev/null || systemctl reload ssh
    log_event INFO "Remote client enabled: $client ($fingerprint)"
    show_success "远程客户端 $client 已启用（$fingerprint）。"
    context_show_commands "$user"
}

remote_status() {
    show_title "远程 Docker 访问状态"
    if [[ ! -r $REMOTE_STATE_DIR/remote.env ]]; then show_info "远程管理：未配置"; return; fi
    local remote_user
    remote_user=$(awk -F= '$1=="remote_user" {print $2}' "$REMOTE_STATE_DIR/remote.env")
    printf '远程用户：%s\nDocker 服务：%s\nSSH 服务：%s\n登记客户端：\n' "$remote_user" \
        "$(systemctl is-active docker 2>/dev/null || printf '未知')" "$(systemctl is-active sshd 2>/dev/null || systemctl is-active ssh 2>/dev/null || printf '未知')"
    if compgen -G "$REMOTE_STATE_DIR/clients/*.env" >/dev/null; then
        awk -F= '/^(client|fingerprint|status)=/{printf "  %s%s", $2, $1=="status"?"\n":" | "}' "$REMOTE_STATE_DIR"/clients/*.env
    else
        printf '  无\n'
    fi
}

remote_disable() {
    require_root
    [[ -r $REMOTE_STATE_DIR/remote.env ]] || { show_info "远程访问尚未配置。"; return; }
    confirm_destructive_action "将删除工具登记的客户端公钥，但不会删除用户。" || return 0
    local user home auth file client
    user=$(awk -F= '$1=="remote_user" {print $2}' "$REMOTE_STATE_DIR/remote.env")
    home=$(getent passwd "$user" | cut -d: -f6)
    auth="$home/.ssh/authorized_keys"
    if [[ -f $auth ]]; then
        for file in "$REMOTE_STATE_DIR"/clients/*.env; do
            [[ -e $file ]] || continue
            client=$(awk -F= '$1=="client" {print $2}' "$file")
            sed -i.bak "/# docker-host-toolkit:${client}$/d" "$auth"
        done
        rm -f "$auth.bak"
    fi
    rm -rf "$REMOTE_STATE_DIR/clients" "$REMOTE_STATE_DIR/remote.env"
    show_success "工具登记的远程访问已禁用。"
}

