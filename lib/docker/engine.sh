#!/usr/bin/env bash

source "$TOOLKIT_ROOT/lib/package/common.sh"

docker_conflicting_package_candidates() {
    case "$PLATFORM_ID" in
        ubuntu|debian)
            printf '%s\n' docker.io docker-doc docker-compose docker-compose-v2 podman-docker containerd runc
            ;;
        fedora)
            printf '%s\n' docker docker-client docker-client-latest docker-common docker-latest \
                docker-latest-logrotate docker-logrotate docker-selinux docker-engine-selinux \
                docker-engine podman-docker containerd runc
            ;;
        rhel|centos|rocky|almalinux)
            printf '%s\n' docker docker-client docker-client-latest docker-common docker-latest \
                docker-latest-logrotate docker-logrotate docker-engine podman podman-docker containerd runc
            ;;
    esac
}

detect_conflicting_packages() {
    local package
    while IFS= read -r package; do
        [[ -n $package ]] || continue
        case "$PLATFORM_ID" in
            ubuntu|debian)
                if dpkg-query -W -f='${db:Status-Abbrev}' "$package" 2>/dev/null | grep -q '^ii '; then
                    printf '%s\n' "$package"
                fi
                ;;
            fedora|centos|rhel|rocky|almalinux)
                if rpm -q "$package" >/dev/null 2>&1; then printf '%s\n' "$package"; fi
                ;;
        esac
    done < <(docker_conflicting_package_candidates)
}

remove_conflicting_packages() {
    (($#)) || return 0
    case "$PLATFORM_ID" in
        ubuntu|debian) apt-get remove -y "$@" ;;
        fedora|centos|rhel|rocky|almalinux)
            if command -v dnf >/dev/null 2>&1; then dnf remove -y "$@"; else yum remove -y "$@"; fi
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

ensure_rpm_repository() {
    local manager=$1 repository_url=$2
    local repository_file=${DOCKER_RPM_REPO_FILE:-/etc/yum.repos.d/docker-ce.repo}
    local dnf_major=4
    if [[ -s $repository_file ]] && grep -q '^\[docker-ce-stable\]' "$repository_file"; then
        return 0
    fi
    if [[ $manager == dnf ]]; then dnf_major=$(dnf_major_version "$manager") || return; fi
    if [[ $manager == dnf && $dnf_major -ge 5 ]]; then
        if ! "$manager" config-manager addrepo --help >/dev/null 2>&1; then
            "$manager" install -y dnf5-plugins
        fi
        "$manager" config-manager addrepo "--from-repofile=$repository_url" --overwrite
    elif [[ $manager == dnf ]]; then
        "$manager" install -y dnf-plugins-core
        "$manager" config-manager --add-repo "$repository_url"
    else
        "$manager" install -y yum-utils
        "$manager" config-manager --add-repo "$repository_url"
    fi
}

dnf_major_version() {
    local manager=${1:-dnf} version
    [[ $manager == dnf ]] || { printf '4'; return; }
    version=$("$manager" --version 2>/dev/null | head -n 1)
    if [[ $version == *dnf5* || $version == *DNF5* ]]; then
        printf '5'
    elif [[ $version =~ ([0-9]+)\. ]]; then
        printf '%s' "${BASH_REMATCH[1]}"
    else
        show_error "无法识别 DNF 版本。"
        return 3
    fi
}

ensure_apt_repository() {
    local source_file=${DOCKER_APT_SOURCE_FILE:-/etc/apt/sources.list.d/docker.list}
    local key_file=${DOCKER_APT_KEY_FILE:-/etc/apt/keyrings/docker.asc}
    local codename=${DOCKER_DIST_CODENAME:-}
    if [[ -z $codename ]]; then
        # shellcheck disable=SC1091
        codename=$(. /etc/os-release && printf '%s' "${VERSION_CODENAME:-}")
    fi
    [[ -n $codename ]] || { show_error "无法确定发行版代号。"; return 3; }
    if [[ -s $source_file && -s $key_file ]] && grep -Fq "https://download.docker.com/linux/$PLATFORM_ID $codename stable" "$source_file"; then
        return 0
    fi
    package_install ca-certificates curl
    install -m 0755 -d "$(dirname "$key_file")" "$(dirname "$source_file")"
    curl -fsSL "https://download.docker.com/linux/$PLATFORM_ID/gpg" -o "$key_file"
    chmod a+r "$key_file"
    printf 'deb [arch=%s signed-by=%s] https://download.docker.com/linux/%s %s stable\n' \
        "$(dpkg --print-architecture)" "$key_file" "$PLATFORM_ID" "$codename" >"$source_file"
}

ensure_docker_repository() {
    case "$PLATFORM_ID" in
        ubuntu|debian) ensure_apt_repository ;;
        fedora|centos|rhel|rocky|almalinux)
            local manager=dnf repository_url
            command -v dnf >/dev/null 2>&1 || manager=yum
            repository_url=$(docker_rpm_repository_url "$PLATFORM_ID")
            ensure_rpm_repository "$manager" "$repository_url"
            ;;
        *) show_error "当前系统尚不支持自动安装：$PLATFORM_NAME"; return 3 ;;
    esac
}

install_docker_packages() {
    case "$PLATFORM_ID" in
        ubuntu|debian)
            apt-get update
            DEBIAN_FRONTEND=noninteractive apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
            ;;
        fedora|centos|rhel|rocky|almalinux)
            local manager=dnf
            command -v dnf >/dev/null || manager=yum
            "$manager" install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
            ;;
        *) show_error "当前系统尚不支持自动安装：$PLATFORM_NAME"; return 3 ;;
    esac
}

update_docker_packages() {
    case "$PLATFORM_ID" in
        ubuntu|debian)
            apt-get update
            DEBIAN_FRONTEND=noninteractive apt-get install --only-upgrade -y \
                docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
            ;;
        fedora|centos|rhel|rocky|almalinux)
            local manager=dnf
            command -v dnf >/dev/null || manager=yum
            "$manager" upgrade -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
            ;;
        *) show_error "当前系统尚不支持自动更新：$PLATFORM_NAME"; return 3 ;;
    esac
}
