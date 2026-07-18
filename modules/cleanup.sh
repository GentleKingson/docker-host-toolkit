#!/usr/bin/env bash

cleanup_docker() {
    command_exists docker || { show_error "Docker 未安装。"; return 1; }
    docker system df
    confirm_destructive_action "将删除所有未使用的容器、网络、镜像和构建缓存。" || return 0
    docker system prune -a --volumes
}

