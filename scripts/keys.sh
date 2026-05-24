#!/usr/bin/env bash
# keys.sh — Collect .bikey files from all mod sources

source "$(dirname "${BASH_SOURCE[0]}")/_common.sh"

sync_keys() {
    local keys_dir="/arma3/server/keys"
    mkdir -p "$keys_dir"

    # Copy base game bikey (always needed)
    if [[ -f "/arma3/server/keys/a3.bikey" ]]; then
        : # already present
    elif find /arma3/server -maxdepth 2 -name "a3.bikey" -exec cp {} "$keys_dir/" \; 2>/dev/null; then
        : # copied from server dir
    fi

    # Copy keys from all mods (workshop + local) in server/mods/
    if [[ -d "/arma3/server/mods" ]]; then
        find -L /arma3/server/mods -name "*.bikey" -exec cp -f {} "$keys_dir/" \; 2>/dev/null || true
    fi

    local key_count
    key_count=$(find "$keys_dir" -name "*.bikey" 2>/dev/null | wc -l)
    log_info "Synced ${key_count} key(s) to ${keys_dir}"
}
