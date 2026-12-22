#!/usr/bin/env bash
# Sharp monotone screenshot helper (grim + slurp + wl-copy + notify-send).
# Usage: screenshot.sh [area|full]

set -euo pipefail

MODE="${1:-area}"
PICTURES_ROOT="${XDG_PICTURES_DIR:-${HOME}/Pictures}"
OUT_DIR="${PICTURES_ROOT}/Screenshots"
mkdir -p "${OUT_DIR}"

STAMP="$(date +'%Y%m%d-%H%M%S')"
OUT_FILE="${OUT_DIR}/shot-${STAMP}.png"

case "${MODE}" in
    area)
        GEOM="$(slurp -b 10101066 -c d4d4d4ff -s 00000000 -w 1)" || exit 0
        [[ -z "${GEOM}" ]] && exit 0
        grim -g "${GEOM}" "${OUT_FILE}"
        ;;
    full)
        grim "${OUT_FILE}"
        ;;
    *)
        printf 'Usage: %s [area|full]\n' "$0" >&2
        exit 2
        ;;
esac

if command -v wl-copy >/dev/null 2>&1; then
    wl-copy --type image/png < "${OUT_FILE}"
fi

if command -v notify-send >/dev/null 2>&1; then
    notify-send -a "Screenshot" "Screenshot saved" "${OUT_FILE##*/}"
fi
