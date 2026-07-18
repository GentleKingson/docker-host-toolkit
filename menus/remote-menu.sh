#!/usr/bin/env bash

remote_menu() {
    while true; do
        show_title "远程 Docker 访问"
        printf '  1. 启用远程访问\n  2. 查看远程访问状态\n  3. 显示客户端命令\n  4. 导出 JSON 信息\n  5. 生成客户端配置脚本\n  6. 禁用远程访问\n  0. 返回\n\n'
        local choice
        read_menu_choice "请输入选项：" '^[0-6]$' choice || return
        case $choice in
            1)
                local user key client
                user=$(read_text "远程用户" dockeradmin)
                key=$(read_text "SSH 公钥文件路径")
                client=$(read_text "客户端名称" client)
                remote_enable "$user" "$key" "$client"
                pause_menu
                ;;
            2) remote_status; pause_menu ;;
            3) context_show_commands; pause_menu ;;
            4) context_export_json; pause_menu ;;
            5) context_export_script; pause_menu ;;
            6) remote_disable; pause_menu ;;
            0) return ;;
        esac
    done
}

