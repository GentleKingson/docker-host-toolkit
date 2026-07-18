#!/usr/bin/env bash

source "$TOOLKIT_ROOT/lib/docker/daemon-config.sh"

restart_docker_after_config() {
    if systemctl restart docker; then
        show_success "Docker 已重启。"
        return 0
    fi
    show_warning "Docker 重启失败，正在恢复原配置。"
    rollback_daemon_json || { show_error "恢复 daemon.json 失败，请立即手动检查。"; return 5; }
    if systemctl restart docker; then
        show_error "新配置无法启动 Docker，已恢复原配置和服务。"
        return 4
    fi
    show_error "已恢复原配置，但 Docker 仍无法启动，请立即检查服务日志。"
    return 5
}

configure_daemon_interactive() {
    require_root
    local fragment
    fragment=$(mktemp)
    cat >"$fragment" <<'EOF'
{
  "log-driver": "json-file",
  "log-opts": {"max-size": "10m", "max-file": "3"},
  "live-restore": true
}
EOF
    show_info "将启用日志轮转和 live-restore。"
    confirm_action "合并到 /etc/docker/daemon.json？" || { rm -f "$fragment"; return; }
    merge_daemon_json "$fragment"
    rm -f "$fragment"
    if confirm_action "现在重启 Docker？"; then restart_docker_after_config || return; fi
}
