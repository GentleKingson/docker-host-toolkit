#!/usr/bin/env bash

read_menu_choice() {
    local prompt=$1 pattern=$2 value
    while true; do
        read -r -p "$prompt" value || return 1
        [[ $value =~ $pattern ]] && { printf -v "$3" '%s' "$value"; return; }
        show_warning "输入无效，请重试。"
    done
}

read_text() {
    local prompt=$1 default=${2:-} value
    read -r -p "$prompt${default:+ [$default]}: " value
    printf '%s' "${value:-$default}"
}

