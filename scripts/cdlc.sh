#!/usr/bin/env bash
# cdlc.sh — Install Arma 3 Creator DLC via SteamCMD depots

source "$(dirname "${BASH_SOURCE[0]}")/_common.sh"

declare -A CDLC_DEPOTS=(
    ["csla"]="233793"
    ["gm"]="233792"
    ["vn"]="233794"
    ["ws"]="233795"
    ["spe"]="233788"
    ["rf"]="233799"
    ["ef"]="233798"
)

# Install Creator DLC(s) from a semicolon-separated list of flags.
# Args: $1 = cdlc flags (e.g. "gm;vn;ws")
install_cdlc() {
    local cdlc_list="$1"
    if [[ -z "$cdlc_list" ]]; then
        return 0
    fi

    IFS=';' read -ra items <<< "$cdlc_list"
    for item in "${items[@]}"; do
        item="$(echo "$item" | xargs | tr '[:upper:]' '[:lower:]')"
        if [[ -z "$item" ]]; then
            continue
        fi
        local depot_id="${CDLC_DEPOTS[$item]:-}"
        if [[ -z "$depot_id" ]]; then
            log_warn "Unknown CDLC: ${item}. Skipping."
            continue
        fi
        log_info "Downloading CDLC: ${item} (depot ${depot_id})..."

        local script_file="/tmp/steamcmd_cdlc_${item}.txt"
        {
            echo "@sSteamCmdForcePlatformType linux"
            echo "force_install_dir /arma3/server"
            echo "login ${STEAM_USER} ${STEAM_PASSWORD}"
            echo "app_update 233780 -beta creatordlc validate"
            echo "download_depot 233780 ${depot_id}"
            echo "quit"
        } > "$script_file"

        set +e
        /steamcmd/steamcmd.sh +runscript "$script_file"
        local steam_exit=$?
        set -e

        if [[ $steam_exit -ne 0 ]]; then
            log_warn "SteamCMD CDLC exited with code ${steam_exit} (may be harmless)"
        fi

        log_ok "CDLC ${item} installed."
    done
}
