#!/usr/bin/env bash

install_menu() {
    while true; do
        show_title "Docker 安装"
        printf '  1. 标准安装\n  2. 查看安装计划\n  3. 修复现有安装\n  0. 返回\n\n'
        local choice
        read_menu_choice "请输入选项：" '^[0-3]$' choice || return
        case $choice in
            1) install_docker_standard; pause_menu ;;
            2) show_install_plan; pause_menu ;;
            3) repair_docker_installation; pause_menu ;;
            0) return ;;
        esac
    done
}
