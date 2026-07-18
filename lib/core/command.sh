#!/usr/bin/env bash

require_root() {
    if ((EUID != 0)); then
        show_error "此操作需要 root 权限，请使用 sudo 重新运行。"
        return 77
    fi
}

command_exists() { command -v "$1" >/dev/null 2>&1; }

