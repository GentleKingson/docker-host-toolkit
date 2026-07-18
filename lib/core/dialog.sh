#!/usr/bin/env bash

_color() { [[ -t 1 && ${NO_COLOR:-} == "" ]]; }
show_title() { printf '\n==================================================\n %s\n==================================================\n\n' "$1"; }
show_info() { printf '%s\n' "$*"; }
show_warning() { _color && printf '\033[33m警告：%s\033[0m\n' "$*" || printf '警告：%s\n' "$*"; }
show_error() { _color && printf '\033[31m错误：%s\033[0m\n' "$*" >&2 || printf '错误：%s\n' "$*" >&2; }
show_success() { _color && printf '\033[32m成功：%s\033[0m\n' "$*" || printf '成功：%s\n' "$*"; }
show_step() { printf '[%s/%s] %s\n' "$1" "$2" "$3"; }
pause_menu() {
    if [[ -t 0 ]]; then
        read -r -p $'\n按 Enter 键继续...' _ || true
    fi
}
