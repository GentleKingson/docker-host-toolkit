#!/usr/bin/env bash

status_word() { "$@" >/dev/null 2>&1 && printf '已安装' || printf '未安装'; }

show_host_summary() {
    printf '系统：%s\n架构：%s\nDocker：%s\nCompose：%s\nBuildx：%s\nSSH：%s\n远程管理：%s\n\n' \
        "$PLATFORM_NAME" "$PLATFORM_ARCH" "$(status_word command_exists docker)" \
        "$(status_word docker compose version)" "$(status_word docker buildx version)" \
        "$(systemctl is-active sshd 2>/dev/null || systemctl is-active ssh 2>/dev/null || printf '未运行')" \
        "$([[ -r ${TOOLKIT_STATE_DIR:-/var/lib/docker-host-toolkit}/remote.env ]] && printf '已配置' || printf '未配置')"
}

main_menu() {
    while true; do
        show_title "Docker Host Toolkit"
        show_host_summary
        cat <<'EOF'
请选择操作：

  1. 安装 Docker
  2. 查看 Docker 状态
  3. Docker 环境诊断
  4. 配置 Docker
  5. 更新 Docker
  6. 配置远程 Docker 访问
  7. 导出 Docker Context 接入信息
  8. 清理 Docker 资源
  9. 卸载 Docker
 10. 查看系统支持信息
  0. 退出

EOF
        local choice; read_menu_choice "请输入选项：" '^(0|[1-9]|10)$' choice || return
        case $choice in
            1) install_menu ;; 2) show_docker_status; pause_menu ;; 3) diagnose_menu ;; 4) configure_daemon_interactive; pause_menu ;;
            5) update_docker; pause_menu ;; 6) remote_menu ;; 7) context_show_commands; pause_menu ;; 8) cleanup_docker; pause_menu ;;
            9) uninstall_docker; pause_menu ;; 10) show_info "支持 Ubuntu、Debian、Fedora、RHEL、CentOS、Rocky Linux 和 AlmaLinux。"; pause_menu ;;
            0) show_info "再见。"; return ;;
        esac
    done
}
