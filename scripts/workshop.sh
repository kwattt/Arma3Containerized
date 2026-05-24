#!/usr/bin/env bash
# workshop.sh — Download and manage Arma 3 Steam Workshop mods

source "$(dirname "${BASH_SOURCE[0]}")/_common.sh"

# Download workshop mods by their Steam Workshop IDs.
# Args: $1 = space-separated list of numeric workshop IDs
install_workshop_mods() {
    local ids="$1"
    if [[ -z "$ids" ]]; then
        return 0
    fi

    # Convert to array for counting
    local id_array=($ids)
    local total=${#id_array[@]}

    log_info "Downloading ${total} workshop mod(s)..."

    # Build a single SteamCMD script — one login, all mods, one quit
    local script_file="/tmp/steamcmd_workshop.txt"
    {
        echo "@sSteamCmdForcePlatformType linux"
        echo "force_install_dir /arma3"
        echo "login ${STEAM_USER} ${STEAM_PASSWORD}"
        for id in "${id_array[@]}"; do
            echo "workshop_download_item 107410 ${id} validate"
        done
        echo "quit"
    } > "$script_file"

    # Track which mod is currently being downloaded by parsing output
    local current_id=""
    local current_idx=0
    local last_pct=0
    local -a failed_ids=()
    local -a ok_ids=()

    set +e
    /steamcmd/steamcmd.sh +runscript "$script_file" 2>&1 | while IFS= read -r line; do
        # Rate limit detected — abort immediately
        if [[ "$line" =~ Rate\ Limit\ Exceeded ]]; then
            log_error "Steam rate limit hit!"
            log_error "Your Steam account has been temporarily locked from logging in."
            log_error "Wait 5-10 minutes before restarting the container."
            kill "$PPID" 2>/dev/null || true
            exit 1
        fi

        # Detect which mod is starting: "workshop_download_item 107410 NNNN validate"
        if [[ "$line" =~ workshop_download_item\ 107410\ ([0-9]+) ]]; then
            current_id="${BASH_REMATCH[1]}"
            ((current_idx++)) || true
            last_pct=0
            echo "[${current_idx}/${total}] ${current_id}..." >&2
        # Progress: "Update state (0x61) downloading, progress: 89.78 (...)"
        elif [[ "$line" =~ Update\ state.*progress:\ ([0-9.]+) ]]; then
            local pct="${BASH_REMATCH[1]}"
            local pct_int="${pct%.*}"
            if (( pct_int / 10 > last_pct / 10 )); then
                last_pct="$pct_int"
                echo "  [${current_idx}/${total}] ${current_id}: ${pct}%" >&2
            fi
        # Success: "Success. Downloaded item NNNN"
        elif [[ "$line" =~ Success.*Downloaded\ item\ ([0-9]+) ]]; then
            local done_id="${BASH_REMATCH[1]}"
            echo "  OK ${done_id}" >&2
        # Error downloading an item
        elif [[ "$line" =~ ERROR!.*item\ ([0-9]+) ]]; then
            local err_id="${BASH_REMATCH[1]}"
            echo "  FAILED ${err_id}" >&2
        # Generic download failure
        elif [[ "$line" =~ Failed\ to\ start\ downloading ]]; then
            echo "  FAILED ${current_id} (download failed)" >&2
        fi
    done
    steam_exit=${PIPESTATUS[0]}
    set -e

    if [[ $steam_exit -ne 0 ]]; then
        log_warn "SteamCMD workshop exited with code ${steam_exit} (may be harmless)"
    fi

    # Build workshop_mods symlinks and collect results
    local mod_links_dir="/arma3/server/workshop_mods"
    mkdir -p "$mod_links_dir"

    local ok=0
    local fail=0

    for id in "${id_array[@]}"; do
        local src="/arma3/steamapps/workshop/content/107410/${id}"
        local dest="$mod_links_dir/${id}"
        if [[ -d "$src" ]]; then
            ln -sfn "$src" "$dest" 2>/dev/null || true
            local size
            size=$(du -sh "$src" 2>/dev/null | cut -f1)
            log_ok "  ${id} ready (${size})"
            ((ok++)) || true
        else
            log_warn "  ${id} missing — not downloaded"
            ((fail++)) || true
        fi
    done

    echo ""
    if [[ $fail -eq 0 ]]; then
        log_ok "All ${ok} workshop mod(s) downloaded successfully."
    else
        log_warn "Workshop summary: ${ok} downloaded, ${fail} failed."
        if [[ $ok -eq 0 ]]; then
            log_error "No workshop mods were downloaded. Possible rate limit or login issue."
        fi
    fi
}

# Parse an Arma 3 Launcher HTML preset file and extract workshop IDs.
# Supports local file paths and remote URLs (http/https).
# Writes newline-separated numeric IDs to stdout.
parse_preset_ids() {
    local source="$1"
    local html_file="$source"

    if [[ -z "$source" ]]; then
        return 0
    fi

    log_info "Parsing mod preset: ${source}"

    # Download from URL if it starts with http
    if [[ "$source" =~ ^https?:// ]]; then
        html_file="/tmp/arma3_preset.html"
        if ! curl -fsSL -o "$html_file" "$source"; then
            log_warn "Failed to download preset from ${source} — skipping preset."
            return 0
        fi
        log_ok "Downloaded preset to ${html_file}"
    elif [[ ! -f "$source" ]]; then
        log_warn "Preset file not found: ${source} — skipping preset."
        return 0
    fi

    # Extract workshop IDs from filedetails/?id=NNNNNN links in the HTML
    local ids
    ids=$(grep -oP 'filedetails/\?id=\K[0-9]+' "$html_file" 2>/dev/null | sort -u)

    if [[ -z "$ids" ]]; then
        log_warn "No workshop IDs found in preset file."
        return 0
    fi

    local count
    count=$(echo "$ids" | wc -l)
    log_ok "Found ${count} workshop mod(s) in preset."

    echo "$ids"
}
