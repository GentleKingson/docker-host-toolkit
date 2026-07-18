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
    case "$PLATFORM_ARCH" in amd64|arm64) ;; *) return 1 ;; esac
    command -v systemctl >/dev/null 2>&1 && [[ -d /run/systemd/system ]] || return 1
    case "$PLATFORM_ID:$PLATFORM_VERSION" in
        ubuntu:22.04|ubuntu:24.04|ubuntu:25.10|ubuntu:26.04|debian:12|debian:13|\
        fedora:43|fedora:44|centos:9|centos:10|rhel:8*|rhel:9*|rhel:10*|\
        rocky:8*|rocky:9*|rocky:10*|almalinux:8*|almalinux:9*|almalinux:10*) return 0 ;;
        *) return 1 ;;
    esac
}

platform_support_tier() {
    case "$PLATFORM_ID" in rocky|almalinux) printf 'compatible' ;; *) printf 'official' ;; esac
}
