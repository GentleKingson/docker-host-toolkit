#!/usr/bin/env bash

check_item() { local label=$1; shift; if "$@" >/dev/null 2>&1; then printf '[通过] %s\n' "$label"; else printf '[失败] %s\n' "$label"; DIAG_FAILURES=$((DIAG_FAILURES + 1)); fi; }

run_quick_diagnosis() {
    show_title "Docker 快速诊断"
    DIAG_FAILURES=0
    check_item "Docker CLI 可用" command_exists docker
    check_item "Docker 服务运行中" systemctl is-active --quiet docker
    check_item "Docker Socket 存在" test -S /var/run/docker.sock
    check_item "Docker daemon 可访问" docker info
    check_item "Compose Plugin 可用" docker compose version
    check_item "Buildx Plugin 可用" docker buildx version
    printf '\n诊断完成：%d 项未通过。\n' "$DIAG_FAILURES"
    ((DIAG_FAILURES == 0))
}

export_diagnosis_report() {
    local output=${1:-"$PWD/docker-diagnosis-$(date +%Y%m%d-%H%M%S).txt"}
    { printf 'Docker Host Toolkit diagnosis\nGenerated: %s\n\n' "$(date -Is)"; show_docker_status; run_quick_diagnosis || true; } >"$output"
    show_success "报告已导出：$output"
}

