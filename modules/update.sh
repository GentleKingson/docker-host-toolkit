#!/usr/bin/env bash

update_docker() {
    require_root
    show_info "当前版本：$(docker --version 2>/dev/null || printf '未安装')"
    confirm_action "更新到官方源中的最新稳定版？" || return 0
    install_docker_packages
    show_success "Docker 软件包已更新：$(docker --version)"
}

