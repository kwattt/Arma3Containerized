#!/usr/bin/env bash
# entrypoint.sh — ARMA 3 Dedicated Server Docker entrypoint
#
# Orchestrates: SteamCMD install → workshop mods → CDLC → keys → launch
# Sources modular scripts from /scripts/

set -euo pipefail

SCRIPTS_DIR="$(dirname "${BASH_SOURCE[0]}")/scripts"

source "${SCRIPTS_DIR}/_common.sh"
source "${SCRIPTS_DIR}/steam.sh"
source "${SCRIPTS_DIR}/workshop.sh"
source "${SCRIPTS_DIR}/cdlc.sh"
source "${SCRIPTS_DIR}/keys.sh"
source "${SCRIPTS_DIR}/launch.sh"

# ═══════════════════════════════════════════════════════════════════════
echo "╔══════════════════════════════════════════════╗"
echo "║       ARMA 3 Dedicated Server Container      ║"
echo "╚══════════════════════════════════════════════╝"
echo ""

# ── Validate credentials ─────────────────────────────────────────────
if [[ -z "${STEAM_USER:-}" ]] || [[ -z "${STEAM_PASSWORD:-}" ]]; then
    log_error "STEAM_USER and STEAM_PASSWORD must be set."
    log_error "The Steam account does not need to own Arma 3."
    log_error "Steam Guard must be disabled, or use a dedicated account."
    exit 1
fi

# ── Install / update server ──────────────────────────────────────────
if ! env_is_truthy "$SKIP_INSTALL"; then
    install_server
fi

# ── Workshop mods (manual IDs + optional preset) ─────────────────────
MOD_IDS="${MODS_WORKSHOP_IDS:-}"

if env_is_set "$MODS_PRESET"; then
    PRESET_IDS=$(parse_preset_ids "$MODS_PRESET")
    if [[ -n "$PRESET_IDS" ]]; then
        MOD_IDS="${MOD_IDS} ${PRESET_IDS}"
    fi
fi

# Trim and deduplicate
MOD_IDS=$(echo "$MOD_IDS" | xargs | tr ' ' '\n' | sort -u | tr '\n' ' ')

if [[ -n "${MOD_IDS// }" ]]; then
    if env_is_truthy "$SKIP_INSTALL"; then
        # Only workshop mods, no server update needed
        install_workshop_mods "$MOD_IDS"
    else
        # Combine server update + workshop mods in one SteamCMD login
        install_server_and_mods "$MOD_IDS"
    fi
fi

# ── Creator DLC ──────────────────────────────────────────────────────
if env_is_set "$ARMA_CDLC"; then
    install_cdlc "$ARMA_CDLC"
fi

# ── Keys ─────────────────────────────────────────────────────────────
if env_is_truthy "${CLEAR_KEYS:-true}"; then
    rm -rf /arma3/server/keys
fi
sync_keys

# ── Final prep ───────────────────────────────────────────────────────
chmod +x /arma3/server/arma3server_x64 2>/dev/null || true
chmod +x /arma3/server/arma3server 2>/dev/null || true
mkdir -p /arma3/configs/profiles

# ── Build launch command ─────────────────────────────────────────────
SERVER_CMD=$(build_launch_command)

log_info "Port:         ${PORT}"
log_info "Config:       ${ARMA_CONFIG}"
log_info "Profile:      ${ARMA_PROFILE}"
log_info "World:        ${ARMA_WORLD}"
log_info "Limit FPS:    ${ARMA_LIMITFPS}"
log_info "Binary:       ${ARMA_BINARY}"

# ── Headless clients ─────────────────────────────────────────────────
HEADLESS=${HEADLESS_CLIENTS:-0}
if [[ "$HEADLESS" -gt 0 ]]; then
    log_info "Headless Clients: ${HEADLESS}"
    HC_CONFIG=$(inject_headless_config)
    SERVER_CMD+=" -config=\"${HC_CONFIG}\""

    for i in $(seq 0 $((HEADLESS - 1))); do
        HC_CMD=$(build_headless_command "$i")
        log_info "Launching headless client ${i}: ${HC_CMD}"
        eval "$HC_CMD" &
    done
fi

# ── Launch ───────────────────────────────────────────────────────────
log_info "Launching server..."
log_info "Command: $(echo "$SERVER_CMD" | tr -s ' ')"

cd /arma3/server
trap 'log_info "Shutting down..."; exit 0' SIGINT SIGTERM
exec $SERVER_CMD
