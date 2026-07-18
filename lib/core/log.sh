#!/usr/bin/env bash

log_event() {
    local level=$1; shift
    local log_dir=${TOOLKIT_LOG_DIR:-/var/log/docker-host-toolkit}
    if [[ ! -d $log_dir ]] && ! mkdir -p "$log_dir" 2>/dev/null; then
        log_dir=${TMPDIR:-/tmp}/docker-host-toolkit
        mkdir -p "$log_dir"
    fi
    printf '%s [%s] %s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$level" "$*" >>"$log_dir/toolkit.log"
}
