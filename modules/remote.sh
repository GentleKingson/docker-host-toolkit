#!/usr/bin/env bash

readonly REMOTE_STATE_DIR=${TOOLKIT_STATE_DIR:-/var/lib/docker-host-toolkit}

validate_public_key() {
    local file=$1
    [[ -r $file ]] || { show_error "无法读取公钥文件：$file"; return 4; }
    ssh-keygen -l -f "$file" >/dev/null 2>&1 || { show_error "SSH 公钥无效：$file"; return 4; }
    [[ $(wc -l <"$file") -eq 1 ]] || { show_error "公钥文件必须只包含一个密钥。"; return 4; }
}

remote_authorized_keys_path() {
    local user=$1 home
    home=$(getent passwd "$user" | cut -d: -f6)
    [[ -n $home ]] || return 1
    printf '%s/.ssh/authorized_keys' "$home"
}

managed_key_upsert() {
    local auth=$1 user=$2 client=$3 key=$4 temp marker
    marker="# docker-host-toolkit:${client}"
    temp=$(mktemp "${auth}.tmp.XXXXXX")
    if ! awk -v marker="$marker" -v replacement="$key $marker" '
        function ends_with(value, suffix) {
            return length(value) >= length(suffix) && substr(value, length(value) - length(suffix) + 1) == suffix
        }
        ends_with($0, marker) {
            if (!written) print replacement
            written = 1
            next
        }
        { print }
        END { if (!written) print replacement }
    ' "$auth" >"$temp"; then
        rm -f "$temp"
        return 1
    fi
    if ! chmod 0600 "$temp" || ! chown "$user:$user" "$temp" || ! mv -f "$temp" "$auth"; then
        rm -f "$temp"
        return 1
    fi
}

managed_key_remove() {
    local auth=$1 user=$2 client=$3 temp marker
    [[ -f $auth ]] || return 0
    marker="# docker-host-toolkit:${client}"
    temp=$(mktemp "${auth}.tmp.XXXXXX")
    if ! awk -v marker="$marker" '
        function ends_with(value, suffix) {
            return length(value) >= length(suffix) && substr(value, length(value) - length(suffix) + 1) == suffix
        }
        !ends_with($0, marker) { print }
    ' "$auth" >"$temp"; then
        rm -f "$temp"
        return 1
    fi
    if ! chmod 0600 "$temp" || ! chown "$user:$user" "$temp" || ! mv -f "$temp" "$auth"; then
        rm -f "$temp"
        return 1
    fi
}

restore_transaction_file() {
    local target=$1 backup=$2 existed=$3
    if ((existed == 1)); then
        cp -p "$backup" "$target"
    else
        rm -f "$target"
    fi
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
    sshd -t || { show_error "sshd 配置验证失败，未修改任何远程权限。"; return 4; }

    local fingerprint key home auth previous_state previous_user="" previous_auth=""
    local user_existed=0 group_member=0 auth_existed=0 previous_auth_existed=0
    local state_existed=0 remote_state_existed=0 transaction client_temp remote_temp
    fingerprint=$(ssh-keygen -lf "$key_file" | awk '{print $2}')
    key=$(<"$key_file")
    install -d -m 0750 "$REMOTE_STATE_DIR/clients"
    previous_state="$REMOTE_STATE_DIR/clients/$client.env"
    if [[ -r $previous_state ]]; then
        previous_user=$(awk -F= '$1=="user" {print $2}' "$previous_state")
    fi

    transaction=$(mktemp -d)
    if [[ -e $previous_state ]]; then cp -p "$previous_state" "$transaction/client.env"; state_existed=1; fi
    if [[ -e $REMOTE_STATE_DIR/remote.env ]]; then cp -p "$REMOTE_STATE_DIR/remote.env" "$transaction/remote.env"; remote_state_existed=1; fi
    client_temp=$(mktemp "$REMOTE_STATE_DIR/clients/.client.XXXXXX")
    remote_temp=$(mktemp "$REMOTE_STATE_DIR/.remote.XXXXXX")
    printf 'client=%s\nuser=%s\nfingerprint=%s\nadded_at=%s\nstatus=active\n' \
        "$client" "$user" "$fingerprint" "$(date '+%Y-%m-%dT%H:%M:%S%z')" >"$client_temp"
    printf 'enabled=1\n' >"$remote_temp"

    if id "$user" >/dev/null 2>&1; then
        user_existed=1
        if id -nG "$user" | tr ' ' '\n' | grep -qx docker; then group_member=1; fi
    elif ! useradd --create-home --shell /bin/bash "$user"; then
        rm -rf "$transaction" "$client_temp" "$remote_temp"
        show_error "创建远程用户失败。"
        return 4
    fi

    home=$(getent passwd "$user" | cut -d: -f6)
    if [[ -z $home ]]; then
        if ((user_existed == 0)); then userdel -r "$user" >/dev/null 2>&1 || true; fi
        restore_transaction_file "$previous_state" "$transaction/client.env" "$state_existed"
        restore_transaction_file "$REMOTE_STATE_DIR/remote.env" "$transaction/remote.env" "$remote_state_existed"
        rm -rf "$transaction" "$client_temp" "$remote_temp"
        show_error "无法确定远程用户主目录，未启用远程访问。"
        return 4
    fi
    auth="$home/.ssh/authorized_keys"
    if [[ -e $auth ]]; then cp -p "$auth" "$transaction/authorized_keys"; auth_existed=1; fi
    if [[ -n $previous_user && $previous_user != "$user" ]] && previous_auth=$(remote_authorized_keys_path "$previous_user"); then
        if [[ -e $previous_auth ]]; then cp -p "$previous_auth" "$transaction/previous_authorized_keys"; previous_auth_existed=1; fi
    fi

    if ! {
        usermod -aG docker "$user" &&
        install -d -m 0700 -o "$user" -g "$user" "$home/.ssh" &&
        touch "$auth" && chown "$user:$user" "$auth" && chmod 0600 "$auth" &&
        { [[ -z $previous_auth ]] || managed_key_remove "$previous_auth" "$previous_user" "$client"; } &&
        managed_key_upsert "$auth" "$user" "$client" "$key" &&
        { systemctl reload sshd 2>/dev/null || systemctl reload ssh; } &&
        mv -f "$client_temp" "$previous_state" &&
        mv -f "$remote_temp" "$REMOTE_STATE_DIR/remote.env";
    }; then
        local rollback_failed=0
        if ((user_existed == 0)); then
            userdel -r "$user" >/dev/null 2>&1 || rollback_failed=1
        else
            restore_transaction_file "$auth" "$transaction/authorized_keys" "$auth_existed" || rollback_failed=1
            if ((group_member == 0)); then
                gpasswd -d "$user" docker >/dev/null 2>&1 || rollback_failed=1
            fi
        fi
        if [[ -n $previous_auth ]]; then
            restore_transaction_file "$previous_auth" "$transaction/previous_authorized_keys" "$previous_auth_existed" || rollback_failed=1
        fi
        restore_transaction_file "$previous_state" "$transaction/client.env" "$state_existed" || rollback_failed=1
        restore_transaction_file "$REMOTE_STATE_DIR/remote.env" "$transaction/remote.env" "$remote_state_existed" || rollback_failed=1
        rm -rf "$transaction" "$client_temp" "$remote_temp"
        if ((rollback_failed == 1)); then
            show_error "回滚未完整完成，请立即检查用户 $user 的 docker 组成员关系和 authorized_keys。"
            return 5
        fi
        show_error "启用远程访问失败，已回滚用户权限、SSH 密钥和状态。"
        return 4
    fi

    rm -rf "$transaction"
    log_event INFO "Remote client enabled: $client ($fingerprint)"
    show_success "远程客户端 $client 已启用（$fingerprint）。"
    context_show_commands "$user"
}

remote_status() {
    show_title "远程 Docker 访问状态"
    if [[ ! -r $REMOTE_STATE_DIR/remote.env ]]; then show_info "远程管理：未配置"; return; fi
    printf 'Docker 服务：%s\nSSH 服务：%s\n登记客户端：\n' \
        "$(systemctl is-active docker 2>/dev/null || printf '未知')" "$(systemctl is-active sshd 2>/dev/null || systemctl is-active ssh 2>/dev/null || printf '未知')"
    if compgen -G "$REMOTE_STATE_DIR/clients/*.env" >/dev/null; then
        awk -F= '/^(client|user|fingerprint|status)=/{printf "  %s%s", $2, $1=="status"?"\n":" | "}' "$REMOTE_STATE_DIR"/clients/*.env
    else
        printf '  无\n'
    fi
}

remote_disable() {
    require_root
    if [[ ! -r $REMOTE_STATE_DIR/remote.env ]] && ! compgen -G "$REMOTE_STATE_DIR/clients/*.env" >/dev/null; then
        show_info "远程访问尚未配置。"
        return
    fi
    confirm_destructive_action "将删除工具登记的客户端公钥，但不会删除用户。" || return 0
    local user auth file client
    for file in "$REMOTE_STATE_DIR"/clients/*.env; do
        [[ -e $file ]] || continue
        client=$(awk -F= '$1=="client" {print $2}' "$file")
        user=$(awk -F= '$1=="user" {print $2}' "$file")
        [[ -n $client && -n $user ]] || { show_error "客户端状态文件无效：$file"; return 4; }
        if auth=$(remote_authorized_keys_path "$user"); then
            managed_key_remove "$auth" "$user" "$client"
        fi
    done
    rm -rf "$REMOTE_STATE_DIR/clients" "$REMOTE_STATE_DIR/remote.env"
    show_success "工具登记的远程访问已禁用。"
}
