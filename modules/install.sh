#!/usr/bin/env bash

source "$TOOLKIT_ROOT/lib/docker/engine.sh"

show_install_plan() {
    cat <<'EOF'
即将执行以下操作：

- 添加 Docker 官方软件源
- 安装 Docker Engine、Compose Plugin 和 Buildx Plugin
- 启用并启动 Docker 服务
- 将调用 sudo 的原始用户加入 docker 组
- 验证安装结果
EOF
}

install_docker_standard() {
    require_root
    platform_supported || { show_error "不支持的系统：$PLATFORM_NAME"; return 3; }
    if command_exists docker; then show_warning "检测到 Docker 已安装：$(docker --version 2>/dev/null || true)"; fi
    show_install_plan
    confirm_action "确认开始安装？" || { show_info "已取消。"; return; }
    show_step 1 5 "准备 Docker 官方软件源"
    install_docker_packages
    show_step 2 5 "启用 Docker 服务"
    systemctl enable docker
    show_step 3 5 "启动 Docker 服务"
    systemctl start docker
    show_step 4 5 "配置用户权限"
    local login_user=${SUDO_USER:-}
    if [[ -n $login_user && $login_user != root ]]; then
        usermod -aG docker "$login_user"
    fi
    show_step 5 5 "验证安装"
    docker version >/dev/null
    docker compose version >/dev/null
    docker buildx version >/dev/null
    log_event INFO "Docker installation completed"
    show_success "Docker 安装完成。${login_user:+用户 $login_user 需重新登录后获得 docker 组权限。}"
}
