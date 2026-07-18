#!/usr/bin/env bash

detect_platform() {
    PLATFORM_ID=unknown PLATFORM_VERSION=unknown PLATFORM_NAME=Linux
    if [[ -r /etc/os-release ]]; then
        # shellcheck disable=SC1091
        source /etc/os-release
        PLATFORM_ID=${ID:-unknown}
        PLATFORM_VERSION=${VERSION_ID:-unknown}
        PLATFORM_NAME=${PRETTY_NAME:-${NAME:-Linux}}
    fi
    PLATFORM_ARCH=$(uname -m)
    case "$PLATFORM_ARCH" in x86_64) PLATFORM_ARCH=amd64 ;; aarch64|arm64) PLATFORM_ARCH=arm64 ;; esac
    export PLATFORM_ID PLATFORM_VERSION PLATFORM_NAME PLATFORM_ARCH
}

platform_supported() {
    case "$PLATFORM_ID" in ubuntu|debian|fedora|centos|rhel|rocky|almalinux) return 0 ;; *) return 1 ;; esac
}

