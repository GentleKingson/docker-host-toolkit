#!/usr/bin/env bash

source "$TOOLKIT_ROOT/lib/docker/engine.sh"

show_install_plan() {
    cat <<'EOF'
即将执行以下操作：

- 添加 Docker 官方软件源
- 检测并处理冲突软件包
- 安装 Docker Engine、Compose Plugin 和 Buildx Plugin
- 启用并启动 Docker 服务
- 将调用 sudo 的原始用户加入 docker 组
- 验证安装结果
EOF
}

prepare_docker_install() {
    local conflicts=() package
    while IFS= read -r package; do
        [[ -n $package ]] && conflicts+=("$package")
    done < <(detect_conflicting_packages)
    ((${#conflicts[@]})) || return 0

    show_warning "检测到冲突软件包：${conflicts[*]}"
    if ((REMOVE_CONFLICTING_PACKAGES == 1)); then
        remove_conflicting_packages "${conflicts[@]}"
    elif [[ -t 0 && $TOOLKIT_ASSUME_YES -eq 0 ]] && confirm_action "是否删除这些冲突软件包？"; then
        remove_conflicting_packages "${conflicts[@]}"
    else
        show_error "安装已停止。确认后重试，或在自动化中显式传入 --remove-conflicts。"
        return 4
    fi
}

install_docker_standard() {
    require_root
    platform_supported || { show_error "不支持的系统：$PLATFORM_NAME"; return 3; }
    if [[ $(platform_support_tier) == compatible ]]; then
        show_warning "$PLATFORM_NAME 使用 CentOS 兼容仓库，Docker 官方不验证此衍生发行版。"
    fi
    if command_exists docker; then show_warning "检测到 Docker 已安装：$(docker --version 2>/dev/null || true)"; fi
    show_install_plan
    confirm_action "确认开始安装？" || { show_info "已取消。"; return; }
    show_step 1 6 "检测冲突软件包"
    prepare_docker_install
    show_step 2 6 "准备 Docker 官方软件源"
    ensure_docker_repository
    install_docker_packages
    show_step 3 6 "启用 Docker 服务"
    systemctl enable docker
    show_step 4 6 "启动 Docker 服务"
    systemctl start docker
    show_step 5 6 "配置用户权限"
    local login_user=${SUDO_USER:-}
    if [[ -n $login_user && $login_user != root ]]; then
        usermod -aG docker "$login_user"
    fi
    show_step 6 6 "验证安装"
    docker version >/dev/null
    docker compose version >/dev/null
    docker buildx version >/dev/null
    log_event INFO "Docker installation completed"
    show_success "Docker 安装完成。${login_user:+用户 $login_user 需重新登录后获得 docker 组权限。}"
}

repair_docker_installation() {
    require_root
    platform_supported || { show_error "不支持的系统：$PLATFORM_NAME"; return 3; }
    show_info "将验证软件源并重新安装缺失的 Docker 软件包。"
    confirm_action "是否继续修复？" || return 0
    ensure_docker_repository
    install_docker_packages
    systemctl enable --now docker
    docker version >/dev/null
    show_success "Docker 安装已修复。"
}
