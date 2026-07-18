#!/usr/bin/env bash

uninstall_docker() {
    require_root
    confirm_destructive_action "将卸载 Docker 软件包，但默认保留 /var/lib/docker 数据。" || return 0
    case "$PLATFORM_ID" in
        ubuntu|debian) apt-get remove -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin ;;
        *) (command -v dnf >/dev/null && dnf remove -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin) || yum remove -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin ;;
    esac
    show_success "Docker 软件包已卸载，数据目录未删除。"
}

