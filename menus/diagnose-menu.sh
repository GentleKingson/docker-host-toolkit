#!/usr/bin/env bash

diagnose_menu() {
    while true; do
        show_title "Docker 环境诊断"
        printf '  1. 执行快速诊断\n  2. 导出诊断报告\n  3. 查看 Docker 服务日志\n  0. 返回\n\n'
        local choice
        read_menu_choice "请输入选项：" '^[0-3]$' choice || return
        case $choice in
            1) run_quick_diagnosis || true; pause_menu ;;
            2) export_diagnosis_report; pause_menu ;;
            3) journalctl -u docker -n 100 --no-pager; pause_menu ;;
            0) return ;;
        esac
    done
}

