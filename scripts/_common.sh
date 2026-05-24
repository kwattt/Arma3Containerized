#!/usr/bin/env bash
# _common.sh — Logging helpers and utility functions
# Source this first in all other scripts.

set -euo pipefail

color_reset='\033[0m'
color_cyan='\033[0;36m'
color_green='\033[0;32m'
color_yellow='\033[1;33m'
color_red='\033[0;31m'

log_info()  { echo -e "${color_cyan}[INFO]${color_reset}  $*" >&2; }
log_ok()    { echo -e "${color_green}[OK]${color_reset}    $*" >&2; }
log_warn()  { echo -e "${color_yellow}[WARN]${color_reset}  $*" >&2; }
log_error() { echo -e "${color_red}[ERROR]${color_reset} $*" >&2; }

# Is the value truthy? (1, true, yes, on — case insensitive)
env_is_truthy() {
    local val
    val="$(echo "${1:-}" | tr '[:upper:]' '[:lower:]')"
    case "$val" in
        1|true|yes|on) return 0 ;;
        *)             return 1 ;;
    esac
}

# Is the environment variable non-empty?
env_is_set() {
    [[ -n "${1:-}" ]]
}
