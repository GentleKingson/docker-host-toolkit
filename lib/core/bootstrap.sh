#!/usr/bin/env bash

source "$TOOLKIT_ROOT/lib/core/dialog.sh"
source "$TOOLKIT_ROOT/lib/core/input.sh"
source "$TOOLKIT_ROOT/lib/core/confirm.sh"
source "$TOOLKIT_ROOT/lib/core/log.sh"
source "$TOOLKIT_ROOT/lib/core/command.sh"
source "$TOOLKIT_ROOT/lib/platform/detect.sh"
source "$TOOLKIT_ROOT/modules/install.sh"
source "$TOOLKIT_ROOT/modules/status.sh"
source "$TOOLKIT_ROOT/modules/diagnose.sh"
source "$TOOLKIT_ROOT/modules/configure.sh"
source "$TOOLKIT_ROOT/modules/update.sh"
source "$TOOLKIT_ROOT/modules/cleanup.sh"
source "$TOOLKIT_ROOT/modules/uninstall.sh"
source "$TOOLKIT_ROOT/modules/remote.sh"
source "$TOOLKIT_ROOT/modules/context-export.sh"
source "$TOOLKIT_ROOT/menus/install-menu.sh"
source "$TOOLKIT_ROOT/menus/diagnose-menu.sh"
source "$TOOLKIT_ROOT/menus/remote-menu.sh"
source "$TOOLKIT_ROOT/menus/main-menu.sh"

TOOLKIT_ASSUME_YES=0
REMOVE_CONFLICTING_PACKAGES=0
DELETE_TOOLKIT_REMOTE_USERS=0

cleanup() { :; }
on_interrupt() { printf '\n'; show_warning "操作已取消。"; exit 130; }

option_has_value() {
    (($# >= 2)) || return 1
    [[ $2 != --* ]]
}

require_bash() {
    if ((BASH_VERSINFO[0] < 3)); then
        show_error "需要 Bash 3.0 或更高版本。"
        exit 2
    fi
}

print_help() {
    cat <<'EOF'
用法: sudo ./docker-toolkit.sh [选项]

不带参数时进入交互式菜单。

  --action ACTION        执行非交互操作
  --yes                  自动确认
  --remote-user USER     远程 Docker 用户
  --public-key-file FILE SSH 公钥文件
  --client-name NAME     客户端名称
  --remote-host HOST     Context 使用的可达主机名或 IP
  --context-name NAME    Docker Context 名称
  --remove-conflicts     允许删除冲突软件包
  --delete-remote-users  禁用远程访问时删除工具创建的用户
  --help                 显示帮助

操作: install, status, diagnose, configure, update, cleanup, uninstall,
      remote-enable, remote-status, remote-disable, context-export
EOF
}

dispatch_action() {
    local action=$1
    case "$action" in
        install) install_docker_standard ;;
        status) show_docker_status ;;
        diagnose) run_quick_diagnosis ;;
        configure) configure_daemon_interactive ;;
        update) update_docker ;;
        cleanup) cleanup_docker ;;
        uninstall) uninstall_docker ;;
        remote-enable) remote_enable "${REMOTE_USER:-dockeradmin}" "${PUBLIC_KEY_FILE:-}" "${CLIENT_NAME:-client}" ;;
        remote-status) remote_status ;;
        remote-disable) remote_disable ;;
        context-export) context_show_commands "${REMOTE_USER:-}" "${REMOTE_HOST:-}" "${CLIENT_NAME:-}" "${CONTEXT_NAME:-production}" ;;
        *) show_error "未知操作：$action"; print_help; return 2 ;;
    esac
}

toolkit_bootstrap() {
    require_bash
    trap cleanup EXIT
    trap on_interrupt INT TERM
    detect_platform

    local action=""
    while (($#)); do
        case "$1" in
            --action) option_has_value "$@" || { show_error "--action 缺少值"; return 2; }; action=$2; shift 2 ;;
            --yes) TOOLKIT_ASSUME_YES=1; shift ;;
            --remote-user) option_has_value "$@" || { show_error "--remote-user 缺少值"; return 2; }; REMOTE_USER=$2; shift 2 ;;
            --public-key-file) option_has_value "$@" || { show_error "--public-key-file 缺少值"; return 2; }; PUBLIC_KEY_FILE=$2; shift 2 ;;
            --client-name) option_has_value "$@" || { show_error "--client-name 缺少值"; return 2; }; CLIENT_NAME=$2; shift 2 ;;
            --remote-host) option_has_value "$@" || { show_error "--remote-host 缺少值"; return 2; }; REMOTE_HOST=$2; shift 2 ;;
            --context-name) option_has_value "$@" || { show_error "--context-name 缺少值"; return 2; }; CONTEXT_NAME=$2; shift 2 ;;
            --remove-conflicts) REMOVE_CONFLICTING_PACKAGES=1; shift ;;
            --delete-remote-users) DELETE_TOOLKIT_REMOTE_USERS=1; shift ;;
            --help|-h) print_help; return ;;
            *) show_error "未知参数：$1"; print_help; return 2 ;;
        esac
    done

    if [[ -n $action ]]; then
        dispatch_action "$action"
    elif [[ -t 0 ]]; then
        main_menu
    else
        show_error "非交互终端必须指定 --action。"
        return 2
    fi
}
