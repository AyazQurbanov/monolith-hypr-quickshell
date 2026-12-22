#!/usr/bin/env bash
# Idempotent dotfiles installer for EndeavourOS Monolith (Hyprland + Quickshell).
# Never runs pacman/sudo and never overwrites ~/.config without backup + confirmation.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_DIR="${XDG_CONFIG_HOME:-${HOME}/.config}"
MODE="symlink"
DRY_RUN=0
ASSUME_YES=0
SELF_TEST=0

usage() {
    cat <<'EOF'
Usage: ./install.sh [options]

Options:
  --dry-run          Print planned actions without modifying any files
  --symlink          Link configs into target directory (default)
  --copy             Copy configs instead of creating symlinks
  --target <dir>     Override config directory (default: $XDG_CONFIG_HOME or ~/.config)
  -y, --yes          Confirm deployment without interactive prompt
  --self-test        Run isolated temporary-directory verification and exit
  -h, --help         Show this help
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run)   DRY_RUN=1; shift ;;
        --symlink)   MODE="symlink"; shift ;;
        --copy)      MODE="copy"; shift ;;
        --target)
            [[ $# -ge 2 ]] || { printf 'Error: --target requires a path\n' >&2; exit 2; }
            TARGET_DIR="$2"; shift 2 ;;
        -y|--yes)    ASSUME_YES=1; shift ;;
        --self-test) SELF_TEST=1; shift ;;
        -h|--help)   usage; exit 0 ;;
        *)
            printf 'Unknown option: %s\n' "$1" >&2
            usage >&2
            exit 2 ;;
    esac
done

log() {
    printf '[%s] %s\n' "$1" "$2"
}

run_self_test() {
    local tmp_root
    tmp_root="$(mktemp -d)"
    trap 'rm -rf "${tmp_root}"' RETURN

    local fake_cfg="${tmp_root}/config"
    mkdir -p "${fake_cfg}/foot"
    printf 'legacy=1\n' > "${fake_cfg}/foot/foot.ini"

    # 1. Dry-run must not mutate existing config
    "${BASH_SOURCE[0]}" --target "${fake_cfg}" --dry-run >/dev/null
    [[ -f "${fake_cfg}/foot/foot.ini" && ! -L "${fake_cfg}/foot" ]] || {
        printf 'FAIL: dry-run mutated target\n' >&2; exit 1
    }

    # 2. Copy mode must back up pre-existing foot/ and deploy all components + scripts
    "${BASH_SOURCE[0]}" --target "${fake_cfg}" --copy --yes >/dev/null
    local backups=("${fake_cfg}"/.monolith-backup-*)
    [[ -f "${backups[0]}/foot/foot.ini" ]] || {
        printf 'FAIL: pre-existing config was not backed up\n' >&2; exit 1
    }
    for comp in hypr/hyprland.conf hypr-scripts/screenshot.sh quickshell/shell.qml foot/foot.ini fuzzel/fuzzel.ini; do
        [[ -e "${fake_cfg}/${comp}" ]] || {
            printf 'FAIL: missing deployed file %s\n' "${comp}" >&2; exit 1
        }
    done

    # 3. Symlink mode (when true POSIX symlinks exist) and idempotent re-run check
    if ln -s "${REPO_DIR}/foot" "${tmp_root}/ln_probe" 2>/dev/null && [[ -L "${tmp_root}/ln_probe" ]]; then
        rm -rf "${tmp_root}/ln_probe"
        "${BASH_SOURCE[0]}" --target "${fake_cfg}" --symlink --yes >/dev/null
        [[ -L "${fake_cfg}/quickshell" ]] || {
            printf 'FAIL: symlink mode did not link quickshell\n' >&2; exit 1
        }
        local count_before count_after
        count_before="$(find "${fake_cfg}" -maxdepth 1 -name '.monolith-backup-*' | wc -l)"
        "${BASH_SOURCE[0]}" --target "${fake_cfg}" --symlink --yes >/dev/null
        count_after="$(find "${fake_cfg}" -maxdepth 1 -name '.monolith-backup-*' | wc -l)"
        [[ "${count_before}" == "${count_after}" ]] || {
            printf 'FAIL: idempotent re-run created redundant backup\n' >&2; exit 1
        }
    else
        rm -rf "${tmp_root}/ln_probe"
    fi

    log "pass" "self-test verified dry-run, backup, deployment, and idempotency"
}

if [[ "${SELF_TEST}" -eq 1 ]]; then
    run_self_test
    exit 0
fi

chmod +x "${REPO_DIR}/scripts/set-wallpaper.sh" "${REPO_DIR}/scripts/screenshot.sh" "${REPO_DIR}/scripts/apply-wallpaper-theme.py" 2>/dev/null || true

COMPONENTS=("hypr" "quickshell" "foot" "fuzzel")
STAMP="$(date +'%Y%m%d-%H%M%S')"
BACKUP_DIR="${TARGET_DIR}/.monolith-backup-${STAMP}"
BACKUP_CREATED=0

log "plan" "mode=${MODE} target=${TARGET_DIR} dry_run=${DRY_RUN}"

if [[ "${DRY_RUN}" -eq 0 && "${ASSUME_YES}" -eq 0 ]]; then
    printf 'Deploy Monolith configs to %s (existing folders backed up to %s)? [y/N] ' "${TARGET_DIR}" "${BACKUP_DIR}"
    read -r reply
    case "${reply}" in
        [yY]|[yY][eE][sS]) ;;
        *) log "abort" "cancelled by user"; exit 0 ;;
    esac
fi

if [[ "${DRY_RUN}" -eq 0 ]]; then
    mkdir -p "${TARGET_DIR}"
fi

backup_if_needed() {
    local dst="$1"
    local name="$2"
    [[ -e "${dst}" || -L "${dst}" ]] || return 0

    if [[ "${DRY_RUN}" -eq 1 ]]; then
        log "dry-run" "would back up ${dst} -> ${BACKUP_DIR}/${name}"
        return 0
    fi

    if [[ "${BACKUP_CREATED}" -eq 0 ]]; then
        mkdir -p "${BACKUP_DIR}"
        BACKUP_CREATED=1
    fi
    mv "${dst}" "${BACKUP_DIR}/${name}"
    log "backup" "${dst} -> ${BACKUP_DIR}/${name}"
}

deploy_item() {
    local src="$1"
    local dst="$2"
    local label="$3"

    if [[ "${MODE}" == "symlink" && -L "${dst}" ]]; then
        local current_target
        current_target="$(readlink "${dst}" || true)"
        if [[ "${current_target}" == "${src}" ]]; then
            log "ok" "${label} already linked"
            return 0
        fi
    fi

    backup_if_needed "${dst}" "${label//\//_}"

    if [[ "${DRY_RUN}" -eq 1 ]]; then
        log "dry-run" "would ${MODE} ${src} -> ${dst}"
        return 0
    fi

    mkdir -p "$(dirname "${dst}")"
    if [[ "${MODE}" == "symlink" ]]; then
        ln -s "${src}" "${dst}"
    else
        cp -a "${src}" "${dst}"
    fi
    log "deploy" "${MODE} ${src} -> ${dst}"
}

for comp in "${COMPONENTS[@]}"; do
    deploy_item "${REPO_DIR}/${comp}" "${TARGET_DIR}/${comp}" "${comp}"
done
deploy_item "${REPO_DIR}/scripts" "${TARGET_DIR}/hypr-scripts" "hypr-scripts"

if [[ "${BACKUP_CREATED}" -eq 1 ]]; then
    log "info" "Backup saved at ${BACKUP_DIR}"
fi
log "done" "Reload Hyprland (hyprctl reload) and start Quickshell (qs)."
