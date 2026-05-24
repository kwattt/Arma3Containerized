#!/usr/bin/env bash
# launch.sh — Build Arma 3 server launch parameters

source "$(dirname "${BASH_SOURCE[0]}")/_common.sh"

# ── Build mod parameter string ─────────────────────────────────────────
build_mod_param() {
    local mod_dirs=()

    # Workshop mods at /arma3/server/mods/@modname
    # Use mods/@name (relative from game dir /arma3/server)
    if [[ -d "/arma3/server/mods" ]]; then
        for d in /arma3/server/mods/*/; do
            [[ -d "$d" ]] && mod_dirs+=("mods/$(basename "${d%/}")")
        done
    fi

    if [[ ${#mod_dirs[@]} -gt 0 ]]; then
        echo " -mod=\"$(IFS=';'; echo "${mod_dirs[*]}")\""
    fi
}

# ── Build servermod parameter ──────────────────────────────────────────
build_servermod_param() {
    local servermod_dirs=()
    if [[ -d "/arma3/servermods" ]]; then
        for d in /arma3/servermods/*/; do
            [[ -d "$d" ]] && servermod_dirs+=("${d%/}")
        done
    fi
    if [[ ${#servermod_dirs[@]} -gt 0 ]]; then
        echo " -serverMod=\"$(IFS=';'; echo "${servermod_dirs[*]}")\""
    fi
}

# ── Build CDLC mod flags ───────────────────────────────────────────────
build_cdlc_flags() {
    local flags=""
    if env_is_set "$ARMA_CDLC"; then
        IFS=';' read -ra items <<< "$ARMA_CDLC"
        for item in "${items[@]}"; do
            item="$(echo "$item" | xargs | tr '[:upper:]' '[:lower:]')"
            [[ -n "$item" ]] && flags+=" -mod=${item}"
        done
    fi
    echo "$flags"
}

# ── Build Arma server launch command ───────────────────────────────────
build_launch_command() {
    local cmd="${ARMA_BINARY}"
    cmd+=" -limitFPS=${ARMA_LIMITFPS}"
    cmd+=" -world=${ARMA_WORLD}"
    cmd+=" -config=\"/arma3/configs/${ARMA_CONFIG}\""
    cmd+=" -port=${PORT}"
    cmd+=" -name=\"${ARMA_PROFILE}\""
    cmd+=" -profiles=\"/arma3/configs/profiles\""
    cmd+=" -pid=/tmp/arma3server.pid"
    cmd+=" -noSound"

    cmd+=" $(build_mod_param)"
    cmd+=" $(build_servermod_param)"
    cmd+=" $(build_cdlc_flags)"

    if env_is_set "$ARMA_PARAMS"; then
        cmd+=" ${ARMA_PARAMS}"
    fi

    echo "$cmd"
}

# ── Build headless client launch command ───────────────────────────────
build_headless_command() {
    local idx="$1"
    local hc_template="${HEADLESS_CLIENTS_PROFILE}"
    local hc_name="${hc_template//\$i/${idx}}"
    hc_name="${hc_name//\$profile/${ARMA_PROFILE}}"

    local cmd="${ARMA_BINARY}"
    cmd+=" -client"
    cmd+=" -connect=127.0.0.1"
    cmd+=" -port=${PORT}"
    cmd+=" -name=\"${hc_name}\""
    cmd+=" -profiles=\"/arma3/configs/profiles\""
    cmd+=" $(build_mod_param)"
    cmd+=" $(build_servermod_param)"
    cmd+=" $(build_cdlc_flags)"
    cmd+=" -noLogs"
    cmd+=" -noSound"

    if env_is_set "$ARMA_PARAMS"; then
        cmd+=" ${ARMA_PARAMS}"
    fi

    echo "$cmd"
}

# ── Inject headless client config lines into a temp copy ───────────────
inject_headless_config() {
    local config_file="/arma3/configs/${ARMA_CONFIG}"
    if [[ ! -f "$config_file" ]]; then
        log_error "Config file not found: ${config_file}"
        return 1
    fi

    local tmp_config="/tmp/arma3_hc.cfg"
    cp "$config_file" "$tmp_config"

    if ! grep -qi "headlessclients\[\]" "$tmp_config"; then
        echo '' >> "$tmp_config"
        echo 'headlessclients[] = {"127.0.0.1"};' >> "$tmp_config"
    fi
    if ! grep -qi "localclient\[\]" "$tmp_config"; then
        echo 'localclient[] = {"127.0.0.1"};' >> "$tmp_config"
    fi

    echo "$tmp_config"
}
