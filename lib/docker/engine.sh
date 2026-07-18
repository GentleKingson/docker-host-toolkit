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

docker_rpm_repository_url() {
    case "$1" in
        fedora) printf 'https://download.docker.com/linux/fedora/docker-ce.repo' ;;
        rhel) printf 'https://download.docker.com/linux/rhel/docker-ce.repo' ;;
        centos|rocky|almalinux) printf 'https://download.docker.com/linux/centos/docker-ce.repo' ;;
        *) return 3 ;;
    esac
}

configure_rpm_repository() {
    local manager=$1 repository_url=$2
    if [[ $manager == dnf ]] && "$manager" config-manager addrepo --help >/dev/null 2>&1; then
        "$manager" config-manager addrepo --from-repofile "$repository_url"
    else
        if [[ $manager == dnf ]]; then
            "$manager" install -y dnf-plugins-core
        else
            "$manager" install -y yum-utils
        fi
        "$manager" config-manager --add-repo "$repository_url"
    fi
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
            local manager=dnf repository_url
            command -v dnf >/dev/null || manager=yum
            repository_url=$(docker_rpm_repository_url "$PLATFORM_ID")
            configure_rpm_repository "$manager" "$repository_url"
            "$manager" install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
            ;;
        *) show_error "当前系统尚不支持自动安装：$PLATFORM_NAME"; return 3 ;;
    esac
}
