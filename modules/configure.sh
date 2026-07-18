#!/usr/bin/env bash

source "$TOOLKIT_ROOT/lib/docker/daemon-config.sh"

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
    if confirm_action "现在重启 Docker？"; then systemctl restart docker; show_success "Docker 已重启。"; fi
}

