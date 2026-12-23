#!/usr/bin/env bash
# Safe, opt-in GRUB2 Monolith theme installer for EndeavourOS.
# Never modifies /etc/default/grub without backup + confirmation; guards systemd-boot systems.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
SRC_THEME_DIR="${SCRIPT_DIR}/monolith"

GRUB_DIR="/boot/grub"
GRUB_DEFAULT="/etc/default/grub"
PALETTE_JSON="${XDG_CONFIG_HOME:-${HOME}/.config}/quickshell/palette.json"
DRY_RUN=0
ASSUME_YES=0
SYNC_PALETTE=0
UNINSTALL=0
SELF_TEST=0

usage() {
    cat <<'EOF'
Usage: sudo ./grub/install-grub-theme.sh [options]

Options:
  --dry-run             Show planned actions without modifying /boot or /etc
  --sync-palette        Build GRUB colors from active quickshell/palette.json
  --palette <path>      Explicit palette.json path (used with --sync-palette)
  --uninstall           Remove Monolith GRUB theme and disable GRUB_THEME
  --grub-dir <dir>      Override GRUB directory (default: /boot/grub)
  --grub-default <file> Override /etc/default/grub path
  -y, --yes             Apply without interactive prompt
  --self-test           Run isolated temp-directory test (no root required)
  -h, --help            Show this help
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run)      DRY_RUN=1; shift ;;
        --sync-palette) SYNC_PALETTE=1; shift ;;
        --palette)      PALETTE_JSON="$2"; SYNC_PALETTE=1; shift 2 ;;
        --uninstall)    UNINSTALL=1; shift ;;
        --grub-dir)     GRUB_DIR="$2"; shift 2 ;;
        --grub-default) GRUB_DEFAULT="$2"; shift 2 ;;
        -y|--yes)       ASSUME_YES=1; shift ;;
        --self-test)    SELF_TEST=1; shift ;;
        -h|--help)      usage; exit 0 ;;
        *)
            printf 'Unknown option: %s\n' "$1" >&2
            usage >&2
            exit 2 ;;
    esac
done

log() {
    printf '[grub:%s] %s\n' "$1" "$2"
}

run_self_test() {
    local tmp_root
    tmp_root="$(mktemp -d)"
    trap 'rm -rf "${tmp_root}"' RETURN

    local fake_grub="${tmp_root}/boot/grub"
    local fake_def="${tmp_root}/etc/default/grub"
    mkdir -p "${fake_grub}" "$(dirname "${fake_def}")"
    cat > "${fake_def}" <<'EOF'
GRUB_DEFAULT=0
GRUB_TIMEOUT=5
GRUB_GFXMODE=auto
EOF

    # 1. Dry-run leaves target untouched
    "${BASH_SOURCE[0]}" --grub-dir "${fake_grub}" --grub-default "${fake_def}" --dry-run >/dev/null
    [[ ! -d "${fake_grub}/themes/monolith" ]] || { printf 'FAIL: dry-run wrote files\n' >&2; exit 1; }

    # 2. Install + palette sync deploys theme.txt, PNG slices, and backs up /etc/default/grub
    "${BASH_SOURCE[0]}" --grub-dir "${fake_grub}" --grub-default "${fake_def}" \
        --palette "${REPO_DIR}/quickshell/palette.json" --yes >/dev/null
    [[ -f "${fake_grub}/themes/monolith/theme.txt" ]] || { printf 'FAIL: missing theme.txt\n' >&2; exit 1; }
    [[ -f "${fake_grub}/themes/monolith/menu_c.png" ]] || { printf 'FAIL: missing menu_c.png\n' >&2; exit 1; }
    [[ -f "${fake_grub}/themes/monolith/select_c.png" ]] || { printf 'FAIL: missing select_c.png\n' >&2; exit 1; }
    grep -q "^GRUB_THEME=\"${fake_grub}/themes/monolith/theme.txt\"$" "${fake_def}" || {
        printf 'FAIL: GRUB_THEME not written\n' >&2; exit 1
    }
    local backups=("${fake_def}".monolith-backup-*)
    [[ -f "${backups[0]}" ]] || { printf 'FAIL: grub default backup missing\n' >&2; exit 1; }

    # 3. Uninstall removes theme directory and GRUB_THEME entry
    "${BASH_SOURCE[0]}" --grub-dir "${fake_grub}" --grub-default "${fake_def}" --uninstall --yes >/dev/null
    [[ ! -d "${fake_grub}/themes/monolith" ]] || { printf 'FAIL: uninstall left theme dir\n' >&2; exit 1; }
    ! grep -q '^GRUB_THEME=' "${fake_def}" || { printf 'FAIL: uninstall left GRUB_THEME\n' >&2; exit 1; }

    log "pass" "self-test verified dry-run, theme build, /etc/default/grub backup/update, and uninstall"
}

if [[ "${SELF_TEST}" -eq 1 ]]; then
    run_self_test
    exit 0
fi

# Guard against EndeavourOS default systemd-boot systems without GRUB
if [[ ! -d "${GRUB_DIR}" || ! -f "${GRUB_DEFAULT}" ]]; then
    log "abort" "GRUB not detected (${GRUB_DIR} or ${GRUB_DEFAULT} missing). EndeavourOS defaults to systemd-boot unless GRUB was chosen at install."
    exit 1
fi

if [[ "${DRY_RUN}" -eq 0 && "${GRUB_DIR}" == "/boot/grub" && "${EUID:-$(id -u)}" -ne 0 ]]; then
    log "error" "Installing into /boot/grub requires root (run with sudo)."
    exit 1
fi

DEST_THEME_DIR="${GRUB_DIR}/themes/monolith"
STAMP="$(date +'%Y%m%d-%H%M%S')"
BACKUP_FILE="${GRUB_DEFAULT}.monolith-backup-${STAMP}"

update_grub_kv() {
    local file="$1"
    local key="$2"
    local value="$3"
    local tmp
    tmp="$(mktemp)"
    awk -v k="${key}" -v v="${value}" '
        BEGIN { done = 0 }
        $0 ~ "^#?" k "=" {
            if (!done) { print k "=" v; done = 1 }
            next
        }
        { print }
        END { if (!done) print k "=" v }
    ' "${file}" > "${tmp}"
    mv "${tmp}" "${file}"
}

remove_grub_key() {
    local file="$1"
    local key="$2"
    local tmp
    tmp="$(mktemp)"
    grep -vE "^${key}=" "${file}" > "${tmp}" || true
    mv "${tmp}" "${file}"
}

regenerate_grub_cfg() {
    if [[ "${GRUB_DIR}" != "/boot/grub" ]]; then
        return 0
    fi
    if command -v grub-mkconfig >/dev/null 2>&1; then
        log "exec" "grub-mkconfig -o ${GRUB_DIR}/grub.cfg"
        grub-mkconfig -o "${GRUB_DIR}/grub.cfg"
    else
        log "warn" "grub-mkconfig not found; run 'sudo grub-mkconfig -o /boot/grub/grub.cfg' manually"
    fi
}

if [[ "${UNINSTALL}" -eq 1 ]]; then
    log "plan" "remove ${DEST_THEME_DIR} and unset GRUB_THEME in ${GRUB_DEFAULT}"
    if [[ "${DRY_RUN}" -eq 1 ]]; then
        exit 0
    fi
    if [[ "${ASSUME_YES}" -eq 0 ]]; then
        printf 'Remove Monolith GRUB theme from %s? [y/N] ' "${GRUB_DIR}"
        read -r reply
        case "${reply}" in [yY]|[yY][eE][sS]) ;; *) log "abort" "cancelled"; exit 0 ;; esac
    fi
    cp -a "${GRUB_DEFAULT}" "${BACKUP_FILE}"
    rm -rf "${DEST_THEME_DIR}"
    remove_grub_key "${GRUB_DEFAULT}" "GRUB_THEME"
    regenerate_grub_cfg
    log "done" "Monolith GRUB theme removed (backup: ${BACKUP_FILE})"
    exit 0
fi

log "plan" "install ${SRC_THEME_DIR} -> ${DEST_THEME_DIR} (sync_palette=${SYNC_PALETTE}, dry_run=${DRY_RUN})"
if [[ "${DRY_RUN}" -eq 1 ]]; then
    log "dry-run" "would back up ${GRUB_DEFAULT} -> ${BACKUP_FILE}"
    log "dry-run" "would set GRUB_THEME=\"${DEST_THEME_DIR}/theme.txt\" and GRUB_GFXMODE=1920x1080,auto"
    exit 0
fi

if [[ "${ASSUME_YES}" -eq 0 ]]; then
    printf 'Install Monolith GRUB theme to %s (backup %s)? [y/N] ' "${DEST_THEME_DIR}" "${BACKUP_FILE}"
    read -r reply
    case "${reply}" in [yY]|[yY][eE][sS]) ;; *) log "abort" "cancelled"; exit 0 ;; esac
fi

mkdir -p "${DEST_THEME_DIR}"
cp -f "${SRC_THEME_DIR}"/*.png "${SRC_THEME_DIR}/theme.txt" "${DEST_THEME_DIR}/"

# Build crisp JetBrains Mono PF2 fonts on target EndeavourOS if TTF + grub-mkfont exist
FONT_MAIN="Unicode Regular 16"
FONT_SMALL="Unicode Regular 14"
JB_TTF="/usr/share/fonts/TTF/JetBrainsMono-Regular.ttf"
if command -v grub-mkfont >/dev/null 2>&1 && [[ -f "${JB_TTF}" ]]; then
    grub-mkfont -s 16 -o "${DEST_THEME_DIR}/jetbrains-mono-16.pf2" "${JB_TTF}"
    grub-mkfont -s 14 -o "${DEST_THEME_DIR}/jetbrains-mono-14.pf2" "${JB_TTF}"
    FONT_MAIN="JetBrains Mono Regular 16"
    FONT_SMALL="JetBrains Mono Regular 14"
    log "font" "generated JetBrains Mono PF2 fonts (16px / 14px)"
fi

PY_BIN=""
if command -v python3 >/dev/null 2>&1 && python3 -c "import sys" >/dev/null 2>&1; then
    PY_BIN="python3"
elif command -v python >/dev/null 2>&1 && python -c "import sys" >/dev/null 2>&1; then
    PY_BIN="python"
fi

if [[ -n "${PY_BIN}" ]]; then
    PY_ARGS=(--out-dir "${DEST_THEME_DIR}" --font-main "${FONT_MAIN}" --font-small "${FONT_SMALL}")
    if [[ "${SYNC_PALETTE}" -eq 1 && -f "${PALETTE_JSON}" ]]; then
        PY_ARGS+=(--palette "${PALETTE_JSON}")
    fi
    "${PY_BIN}" "${SRC_THEME_DIR}/build-grub-theme.py" "${PY_ARGS[@]}"
fi

cp -a "${GRUB_DEFAULT}" "${BACKUP_FILE}"
update_grub_kv "${GRUB_DEFAULT}" "GRUB_THEME" "\"${DEST_THEME_DIR}/theme.txt\""
update_grub_kv "${GRUB_DEFAULT}" "GRUB_GFXMODE" "1920x1080,auto"
# Ensure graphical menu is active instead of console-only mode
sed -i 's/^GRUB_TERMINAL_OUTPUT="console"/#GRUB_TERMINAL_OUTPUT="console"/' "${GRUB_DEFAULT}" 2>/dev/null || true

regenerate_grub_cfg
log "done" "Monolith GRUB theme installed (backup: ${BACKUP_FILE})"
