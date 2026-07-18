#!/usr/bin/env bash

package_install() {
    case "$PLATFORM_ID" in
        ubuntu|debian) apt-get update; DEBIAN_FRONTEND=noninteractive apt-get install -y "$@" ;;
        fedora) dnf install -y "$@" ;;
        centos|rhel|rocky|almalinux) (command -v dnf >/dev/null && dnf install -y "$@") || yum install -y "$@" ;;
        *) show_error "不支持的软件包平台：$PLATFORM_ID"; return 3 ;;
    esac
}

