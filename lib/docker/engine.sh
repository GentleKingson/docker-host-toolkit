#!/usr/bin/env bash

source "$TOOLKIT_ROOT/lib/package/common.sh"

remove_conflicting_packages() {
    case "$PLATFORM_ID" in
        ubuntu|debian)
            local pkg
            for pkg in docker.io docker-doc docker-compose podman-docker containerd runc; do
                if dpkg-query -W "$pkg" >/dev/null 2>&1; then
                    apt-get remove -y "$pkg"
                fi
            done
            ;;
    esac
}

install_docker_packages() {
    case "$PLATFORM_ID" in
        ubuntu|debian)
            package_install ca-certificates curl
            install -m 0755 -d /etc/apt/keyrings
            curl -fsSL "https://download.docker.com/linux/$PLATFORM_ID/gpg" -o /etc/apt/keyrings/docker.asc
            chmod a+r /etc/apt/keyrings/docker.asc
            local codename
            # shellcheck disable=SC1091
            codename=$(. /etc/os-release && printf '%s' "${VERSION_CODENAME:-}")
            [[ -n $codename ]] || { show_error "无法确定发行版代号。"; return 3; }
            printf 'deb [arch=%s signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/%s %s stable\n' \
                "$(dpkg --print-architecture)" "$PLATFORM_ID" "$codename" >/etc/apt/sources.list.d/docker.list
            apt-get update
            DEBIAN_FRONTEND=noninteractive apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
            ;;
        fedora|centos|rhel|rocky|almalinux)
            local manager=dnf; command -v dnf >/dev/null || manager=yum
            "$manager" install -y "${manager}-plugins-core"
            "$manager" config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo
            "$manager" install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
            ;;
        *) show_error "当前系统尚不支持自动安装：$PLATFORM_NAME"; return 3 ;;
    esac
}
