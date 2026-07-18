#!/usr/bin/env bash

confirm_action() {
    ((TOOLKIT_ASSUME_YES == 1)) && return 0
    local answer
    read -r -p "${1:-是否继续？} [y/N] " answer
    [[ $answer =~ ^[Yy]$ ]]
}

confirm_destructive_action() {
    ((TOOLKIT_ASSUME_YES == 1)) && return 0
    local answer
    show_warning "$1"
    read -r -p "请输入 YES 确认: " answer
    [[ $answer == YES ]]
}

