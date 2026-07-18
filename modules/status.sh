#!/usr/bin/env bash

_value_or_na() {
    local output
    if output=$("$@" 2>/dev/null); then
        printf '%s' "${output:-不可用}"
    else
        printf '不可用'
    fi
}

show_docker_status() {
    show_title "Docker 状态"
    printf '%-22s %s\n' \
        "系统" "$PLATFORM_NAME" \
        "架构" "$PLATFORM_ARCH" \
        "Docker Engine" "$(_value_or_na docker version --format '{{.Server.Version}}')" \
        "Docker CLI" "$(_value_or_na docker version --format '{{.Client.Version}}')" \
        "Compose" "$(_value_or_na docker compose version --short)" \
        "Buildx" "$(_value_or_na docker buildx version)" \
        "Docker 服务" "$(_value_or_na systemctl is-active docker)" \
        "containerd 服务" "$(_value_or_na systemctl is-active containerd)" \
        "Docker Socket" "$(_value_or_na stat -c '%A %U:%G' /var/run/docker.sock)" \
        "当前用户" "$(id -un)" \
        "docker 组权限" "$(id -nG | tr ' ' '\n' | grep -qx docker && printf '是' || printf '否')"
    if docker info >/dev/null 2>&1; then
        docker info --format $'容器数量              {{.Containers}}\n镜像数量              {{.Images}}\n数据目录              {{.DockerRootDir}}\n存储驱动              {{.Driver}}\nCgroup 版本           {{.CgroupVersion}}'
        docker system df 2>/dev/null || true
    fi
}
