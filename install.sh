#!/usr/bin/env bash
#
# install.sh — idempotent installer and read-only checker for Atelier.
#
# Usage:
#   ./install.sh                            # install/stow shell, bin, hypr into $HOME
#   ./install.sh shell                      # same as above
#   ./install.sh ai                         # install pinned OpenCode AI client bridge
#   ./install.sh access                     # launch interactive Access (login/lock) wizard
#   ./install.sh --dry-run [target]         # preview changes without modifying $HOME
#   ./install.sh --check                    # read-only audit of installed symlinks
#   ./install.sh --migrate-from /path/old   # retire old symlinks from a previous checkout first
#
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DRY_RUN=0
CHECK_ONLY=0
MIGRATE_FROM=""
TARGET=""

info()  { printf '\033[1;34m::\033[0m %s\n' "$*"; }
warn()  { printf '\033[1;33m::\033[0m %s\n' "$*"; }
ok()    { printf '\033[1;32m::\033[0m %s\n' "$*"; }
error() { printf '\033[1;31m::\033[0m %s\n' "$*" >&2; exit 1; }

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run) DRY_RUN=1; shift ;;
        --check) CHECK_ONLY=1; shift ;;
        --migrate-from)
            [[ $# -ge 2 ]] || error "--migrate-from requires a directory path"
            MIGRATE_FROM="$2"; shift 2 ;;
        shell|ai|access)
            [[ -z "$TARGET" ]] || error "Unexpected extra target: $1"
            TARGET="$1"; shift ;;
        -h|--help)
            sed -n '2,12p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
            exit 0 ;;
        *) error "Unknown argument: $1" ;;
    esac
done
TARGET="${TARGET:-shell}"

PACKAGES=(shell bin hypr)

legacy_link() {
    [[ -n "$MIGRATE_FROM" && -L "$1" ]] || return 1
    local resolved
    resolved="$(readlink -m "$1")" || return 1
    [[ "$resolved" == "$MIGRATE_FROM"/* || "$resolved" == "$MIGRATE_FROM" ]]
}

# Check ancestors first, including migration-only paths outside the Stow tree.
check_directory() {
    local dir="$1"
    [[ "$dir" == "$HOME" || "$dir" == / ]] && return 0
    [[ "$dir" == /* ]] || error "Expected an absolute directory: $dir"
    local parent="${dir%/*}"
    check_directory "${parent:-/}"
    if [[ -L "$dir" ]]; then
        if [[ "$dir" == "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/atelier" ]] && legacy_link "$dir"; then
            return 0
        fi
        error "Refusing to install through directory symlink: $dir"
    fi
    [[ ! -e "$dir" || -d "$dir" ]] || error "Expected a directory: $dir"
}

preflight_shell() {
    local pkg dir
    if [[ $DRY_RUN -eq 0 ]]; then
        command -v stow >/dev/null 2>&1 || error "GNU stow is required"
    fi
    if [[ -n "$MIGRATE_FROM" ]]; then
        MIGRATE_FROM="$(readlink -m "$MIGRATE_FROM")"
        check_directory "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/atelier"
        check_directory "$HOME/.config/hypr"
        check_directory "$HOME/.local/bin"
    fi
    for pkg in "${PACKAGES[@]}"; do
        [[ -d "$SCRIPT_DIR/$pkg" ]] || error "Missing package directory: $pkg"
        while IFS= read -r -d '' dir; do
            check_directory "$HOME/${dir#"$SCRIPT_DIR/$pkg/"}"
        done < <(find "$SCRIPT_DIR/$pkg" -mindepth 1 -type d -name __pycache__ -prune -o -type d -print0)
    done
}

# Retire only symlinks (live or dangling) pointing inside MIGRATE_FROM.
retire_link_if_owned() {
    local target="$1"
    legacy_link "$target" || return 0
    if [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] would retire legacy symlink: $target -> $(readlink "$target")"
    else
        rm -- "$target"
        info "retired legacy symlink: $target"
    fi
}

migrate_legacy_links() {
    [[ -n "$MIGRATE_FROM" ]] || return 0
    local config_home="${XDG_CONFIG_HOME:-$HOME/.config}"

    # Folded directory symlink or per-file symlinks in ~/.config/quickshell/atelier
    if [[ -L "$config_home/quickshell/atelier" ]]; then
        retire_link_if_owned "$config_home/quickshell/atelier"
    elif [[ -d "$config_home/quickshell/atelier" ]]; then
        local entry
        while IFS= read -r -d '' entry; do
            retire_link_if_owned "$entry"
        done < <(find "$config_home/quickshell/atelier" -maxdepth 2 -type l -print0)
    fi

    # Legacy shell lifecycle binaries & Hyprland display_controls helper
    local rel
    for rel in \
        ".local/bin/desktop-shell" \
        ".local/bin/desktop-polkit" \
        ".local/bin/desktop-control" \
        ".local/bin/desktop-lock" \
        ".local/bin/dotfiles-keep-awake.sh" \
        ".config/hypr/display_controls.lua"; do
        retire_link_if_owned "$HOME/$rel"
    done
}

safe_stow() {
    local pkg="$1"
    if [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] would stow: $pkg -> $HOME"
        return 0
    fi
    local f rel target bak
    while IFS= read -r -d '' f; do
        rel="${f#"$SCRIPT_DIR/$pkg/"}"
        case "$rel" in */__pycache__/*|*.pyc|*.pyo) continue ;; esac
        target="$HOME/$rel"
        if [[ -L "$target" ]]; then
            case "$(readlink -m "$target")" in
                "$SCRIPT_DIR"/*) continue ;;
                *)
                    bak="$target.pre-atelier.$(date +%Y%m%d%H%M%S)"
                    warn "backing up conflicting symlink $target -> $bak"
                    mkdir -p "$(dirname "$bak")"
                    mv -- "$target" "$bak"
                    ;;
            esac
        elif [[ -e "$target" ]]; then
            case "$(readlink -f "$target")" in "$SCRIPT_DIR"/*) continue ;; esac
            bak="$target.pre-atelier.$(date +%Y%m%d%H%M%S)"
            warn "backing up existing file $target -> $bak"
            mkdir -p "$(dirname "$bak")"
            mv -- "$target" "$bak"
        fi
    done < <(find "$SCRIPT_DIR/$pkg" -type f -print0)
    stow -R --no-folding '--ignore=(^|/)__pycache__($|/)|\.py[co]$' -t "$HOME" -d "$SCRIPT_DIR" "$pkg"
    ok "stowed $pkg"
}

check_install() {
    local drift=0
    local pkg f rel target
    for pkg in "${PACKAGES[@]}"; do
        while IFS= read -r f; do
            rel="${f#"$SCRIPT_DIR/$pkg/"}"
            case "$rel" in */__pycache__/*|*.pyc|*.pyo) continue ;; esac
            target="$HOME/$rel"
            if [[ ! -e "$target" ]]; then
                printf '[DRIFT] %s: %s\n' "$target" "$([[ -L "$target" ]] && echo 'broken link' || echo 'missing')"
                drift=$((drift + 1))
            elif [[ "$(readlink -f "$target")" != "$(readlink -f "$f")" ]]; then
                printf '[DRIFT] %s: not linked to %s\n' "$target" "$f"
                drift=$((drift + 1))
            fi
        done < <(find "$SCRIPT_DIR/$pkg" -type f | sort)
    done
    if ! command -v "${ATELIER_QS_BINARY:-qs}" >/dev/null 2>&1; then
        printf '[DRIFT] quickshell: qs binary not found in PATH\n'
        drift=$((drift + 1))
    fi
    if [[ $drift -eq 0 ]]; then
        printf '[OK] Atelier installation matches %s\n' "$SCRIPT_DIR"
        return 0
    fi
    return 1
}

if [[ $CHECK_ONLY -eq 1 ]]; then
    check_install
    exit $?
fi

case "$TARGET" in
    shell)
        preflight_shell
        migrate_legacy_links
        for pkg in "${PACKAGES[@]}"; do
            safe_stow "$pkg"
        done
        info "Preview: desktop-shell preview"
        info "Start:   desktop-shell start"
        ;;
    ai)
        if [[ $DRY_RUN -eq 1 ]]; then
            info "[dry-run] would run scripts/setup_ai.py"
        else
            python3 -B "$SCRIPT_DIR/scripts/setup_ai.py"
        fi
        ;;
    access)
        if [[ $DRY_RUN -eq 1 ]]; then
            info "[dry-run] would run access/setup-access.sh"
        else
            "$SCRIPT_DIR/access/setup-access.sh"
        fi
        ;;
esac
