#!/usr/bin/env bash
# steam.sh — Install / update Arma 3 Dedicated Server via SteamCMD

source "$(dirname "${BASH_SOURCE[0]}")/_common.sh"

install_server() {
    log_info "Installing / Updating Arma 3 Dedicated Server (branch: ${STEAM_BRANCH})..."

    local branch_args=()
    if env_is_set "$STEAM_BRANCH" && [[ "$STEAM_BRANCH" != "public" ]]; then
        branch_args+=("-beta" "$STEAM_BRANCH")
    fi
    if env_is_set "$STEAM_BRANCH_PASSWORD"; then
        branch_args+=("-betapassword" "$STEAM_BRANCH_PASSWORD")
    fi

    local validate=""
    if env_is_truthy "$STEAM_VALIDATE"; then
        validate="validate"
    fi

    # SteamCMD often exits non-zero even on success — tolerate it
    set +e
    /steamcmd/steamcmd.sh \
        +@sSteamCmdForcePlatformType linux \
        +@ShutdownOnFailedCommand 0 \
        +force_install_dir /arma3/server \
        +login "${STEAM_USER}" "${STEAM_PASSWORD}" \
        +app_update 233780 ${validate:-} "${branch_args[@]}" \
        +quit
    local steam_exit=$?
    set -e

    if [[ $steam_exit -ne 0 ]]; then
        log_warn "SteamCMD exited with code ${steam_exit} (may be harmless)"
    fi

    log_ok "Server installation / update complete."
}

# Combined: install server + download workshop mods in one SteamCMD session.
# This avoids hitting Steam rate limits from back-to-back logins.
# Args: $1 = space-separated list of workshop IDs
install_server_and_mods() {
    local ids="$1"

    local branch_args=()
    if env_is_set "$STEAM_BRANCH" && [[ "$STEAM_BRANCH" != "public" ]]; then
        branch_args+=("-beta" "$STEAM_BRANCH")
    fi
    if env_is_set "$STEAM_BRANCH_PASSWORD"; then
        branch_args+=("-betapassword" "$STEAM_BRANCH_PASSWORD")
    fi

    local validate=""
    if env_is_truthy "$STEAM_VALIDATE"; then
        validate="validate"
    fi

    # Count IDs for logging
    local id_array=($ids)
    local total=${#id_array[@]}

    log_info "Server update + ${total} workshop mod(s) in one Steam session..."

    local script_file="/tmp/steamcmd_combined.txt"
    {
        echo "@sSteamCmdForcePlatformType linux"
        echo "@ShutdownOnFailedCommand 0"
        echo "force_install_dir /arma3/server"
        echo "login ${STEAM_USER} ${STEAM_PASSWORD}"
        echo "app_update 233780 ${validate:-} ${branch_args[*]}"
        echo "force_install_dir /arma3"
        for id in "${id_array[@]}"; do
            echo "workshop_download_item 107410 ${id} validate"
        done
        echo "quit"
    } > "$script_file"

    set +e
    local last_pct=0
    local current_id=""
    local current_idx=0
    /steamcmd/steamcmd.sh +runscript "$script_file" 2>&1 | while IFS= read -r line; do
        # Rate limit
        if [[ "$line" =~ Rate\ Limit\ Exceeded ]]; then
            log_error "Steam rate limit hit! Wait 5-10 minutes before restarting."
            kill "$PPID" 2>/dev/null || true
            exit 1
        fi
        # Server update status
        if [[ "$line" =~ Success.*App\ \'233780 ]]; then
            echo "  Server: up to date" >&2
        fi
        # Workshop mod starting
        if [[ "$line" =~ workshop_download_item\ 107410\ ([0-9]+) ]]; then
            current_id="${BASH_REMATCH[1]}"
            ((current_idx++)) || true
            last_pct=0
            echo "  [${current_idx}/${total}] ${current_id}..." >&2
        fi
        # Progress
        if [[ "$line" =~ Update\ state.*progress:\ ([0-9.]+) ]]; then
            local pct="${BASH_REMATCH[1]}"
            local pct_int="${pct%.*}"
            if (( pct_int / 10 > last_pct / 10 )); then
                last_pct="$pct_int"
                echo "    ${pct}%" >&2
            fi
        fi
        # Download complete
        if [[ "$line" =~ Success.*Downloaded\ item\ ([0-9]+).*\(([0-9]+)\ bytes\) ]]; then
            local done_id="${BASH_REMATCH[1]}"
            local bytes="${BASH_REMATCH[2]}"
            local size_fmt
            size_fmt=$(numfmt --to=iec --suffix=B "$bytes" 2>/dev/null || echo "${bytes}B")
            echo "    done (${size_fmt})" >&2
        fi
    done
    local steam_exit=${PIPESTATUS[0]}
    set -e

    if [[ $steam_exit -ne 0 ]]; then
        log_warn "SteamCMD exited with code ${steam_exit} (may be harmless)"
    fi

    log_ok "Server installation / update complete."

    # Place mods in /arma3/server/mods/@modname (standard Arma convention: game dir)
    local mods_dir="/arma3/server/mods"
    mkdir -p "$mods_dir"

    local ok=0
    local fail=0

    set +e  # du and grep can be flaky on large/weird workshop mods
    for id in "${id_array[@]}"; do
        local src="/arma3/steamapps/workshop/content/107410/${id}"
        if [[ -d "$src" ]]; then
            # Extract mod name from meta.cpp or mod.cpp
            local mod_name=""
            for f in "$src/meta.cpp" "$src/mod.cpp"; do
                if [[ -f "$f" ]]; then
                    mod_name=$(grep -oP '^\s*name\s*=\s*"\K[^"]+' "$f" 2>/dev/null | head -1)
                    [[ -n "$mod_name" ]] && break
                fi
            done
            # Fallback to numeric ID if meta.cpp doesn't exist or has no name
            [[ -z "$mod_name" ]] && mod_name="$id"
            # Normalize mod name: lowercase, replace spaces/special chars with _, prefix @
            # Remove apostrophes and other filesystem-unfriendly characters
            mod_name="${mod_name//\'/}"
            mod_name="${mod_name//:/_}"
            mod_name="${mod_name//+/_}"
            mod_name="${mod_name// /_}"
            mod_name="@${mod_name,,}"

            local dest="$mods_dir/${mod_name}"

            # Arma Linux doesn't follow symlinks — move the actual dir into mods/
            # Then symlink from steamapps back so SteamCMD sees it on next update
            if [[ ! -d "$dest" ]] && [[ ! -L "$src" ]]; then
                mv "$src" "$dest" 2>/dev/null || true
                ln -sfn "$dest" "$src" 2>/dev/null || true  # symlink back for SteamCMD
            fi

            # If still not there (cross-device?), symlink as fallback
            if [[ ! -d "$dest" ]]; then
                ln -sfn "$src" "$dest" 2>/dev/null || true
            fi

            # Fix: recursively lowercase all filenames inside the mod (Linux server requirement)
            # Run on the final location (dest) since we may have moved it
            local fix_target="$dest"
            [[ -d "$fix_target" ]] || fix_target="$src"
            # First lowercase files (depth-first), then directories
            find "$fix_target" -depth -not -path '*/.*' \( -type f -o -type d \) -name '*[A-Z]*' 2>/dev/null | while IFS= read -r f; do
                local dir2="$(dirname "$f")"
                local base2="$(basename "$f")"
                local lower2
                lower2=$(echo "$base2" | tr '[:upper:]' '[:lower:]')
                if [[ "$base2" != "$lower2" ]]; then
                    mv -f "$f" "$dir2/$lower2" 2>/dev/null || true
                fi
            done
            local size=""
            size=$(du -sh "$src" 2>/dev/null | cut -f1) || size="unknown"
            log_ok "  ${mod_name} (${id}) ready (${size})"
            ((ok++)) || true
        else
            log_warn "  ${id} missing — not downloaded"
            ((fail++)) || true
        fi
    done
    set -e

    echo ""
    if [[ $fail -eq 0 ]]; then
        log_ok "All ${ok} workshop mod(s) downloaded successfully."
    else
        log_warn "Workshop summary: ${ok} downloaded, ${fail} failed."
    fi
}
