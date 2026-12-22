#!/usr/bin/env bash
# Wallpaper + adaptive theme switcher (swaybg + apply-wallpaper-theme.py).
# Usage:
#   set-wallpaper.sh                 # restore last wallpaper or solid #101010 floor
#   set-wallpaper.sh <image-path>    # apply wallpaper and adapt all theme colors
#   set-wallpaper.sh --pick          # choose wallpaper via fuzzel --dmenu
#   set-wallpaper.sh --reset         # reset to pure monochrome #101010

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
THEME_TOOL="${SCRIPT_DIR}/apply-wallpaper-theme.py"
STATE_DIR="${XDG_STATE_HOME:-${HOME}/.local/state}/monolith"
STATE_FILE="${STATE_DIR}/wallpaper"
WALLPAPER_DIR="${WALLPAPER_DIR:-${XDG_PICTURES_DIR:-${HOME}/Pictures}/Wallpapers}"
DEFAULT_BG="#101010"

apply_swaybg_solid() {
    local hex="$1"
    command -v swaybg >/dev/null 2>&1 || return 0
    pkill -x swaybg >/dev/null 2>&1 || true
    nohup swaybg -c "${hex}" -m solid >/dev/null 2>&1 &
}

apply_swaybg_image() {
    local img="$1"
    command -v swaybg >/dev/null 2>&1 || return 0
    pkill -x swaybg >/dev/null 2>&1 || true
    nohup swaybg -i "${img}" -m fill >/dev/null 2>&1 &
}

apply_image() {
    local img="$1"
    if [[ ! -f "${img}" ]]; then
        printf 'Wallpaper not found: %s\n' "${img}" >&2
        exit 2
    fi
    if command -v python3 >/dev/null 2>&1 && [[ -f "${THEME_TOOL}" ]]; then
        python3 "${THEME_TOOL}" "${img}"
    fi
    mkdir -p "${STATE_DIR}"
    printf '%s\n' "${img}" > "${STATE_FILE}"
    apply_swaybg_image "${img}"
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a "Theme" "Wallpaper & palette updated" "${img##*/}"
    fi
}

reset_monolith() {
    if command -v python3 >/dev/null 2>&1 && [[ -f "${THEME_TOOL}" ]]; then
        python3 "${THEME_TOOL}" --reset
    fi
    rm -f "${STATE_FILE}"
    apply_swaybg_solid "${DEFAULT_BG}"
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a "Theme" "Monolith palette restored" "#101010 solid"
    fi
}

pick_wallpaper() {
    if ! command -v fuzzel >/dev/null 2>&1; then
        printf 'fuzzel is required for --pick\n' >&2
        exit 1
    fi
    local list="[Reset Monolith #101010]"
    if [[ -d "${WALLPAPER_DIR}" ]]; then
        local found
        found="$(find "${WALLPAPER_DIR}" -maxdepth 2 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) | sort)"
        if [[ -n "${found}" ]]; then
            list+=$'\n'"${found}"
        fi
    fi
    local choice
    choice="$(printf '%s\n' "${list}" | fuzzel --dmenu --prompt='WALL > ')" || exit 0
    [[ -z "${choice}" ]] && exit 0
    if [[ "${choice}" == "[Reset Monolith #101010]" ]]; then
        reset_monolith
    else
        apply_image "${choice}"
    fi
}

case "${1:-}" in
    "")
        if [[ -f "${STATE_FILE}" ]]; then
            SAVED="$(head -n1 "${STATE_FILE}")"
            if [[ -f "${SAVED}" ]]; then
                apply_swaybg_image "${SAVED}"
                exit 0
            fi
        fi
        apply_swaybg_solid "${DEFAULT_BG}"
        ;;
    --reset)
        reset_monolith
        ;;
    --pick)
        pick_wallpaper
        ;;
    *)
        apply_image "$1"
        ;;
esac
