#!/bin/bash
# ==============================================================================
# @meta_name        : _setup.sh
# @meta_version     : 1.1.0
# @meta_date        : 2026-12-23
# @desc_short       : 'lpex arch clean --setup' — missing tools and automatic cleaning.
# @notes            : Can be repeated at any time, it only rewrites its own files.
# ==============================================================================

# ==============================================================================
# --- Script Internals ---
# ==============================================================================
FILE_CLEAN_HOOK="/etc/pacman.d/hooks/95-lpex-clean-cache.hook"              # pacman runs it after every transaction

# Install command per missing manager
declare -gA CMD_INSTALL_MANAGER=(
    [yay]='sudo pacman -S --needed git base-devel && path_build=$(mktemp -d) && git clone https://aur.archlinux.org/yay-bin.git "$path_build" && cd "$path_build" && makepkg -si'
    [npm]="sudo pacman -S --needed npm"
    [uv]="sudo pacman -S --needed uv"
    [pip]="sudo pacman -S --needed python-pip"
    [go]="sudo pacman -S --needed go"
)

# --- _clean_setup ---
# @desc_short  : Installs missing programs and enables the automatic cleaning.
# @usage       : _clean_setup <manager...>
# ==============================================================================
function _clean_setup {
    local manager count_failed=0

    # Without a terminal the empty answer would count as yes
    if [[ ! -t 0 ]] && ! (( ARG_ONLY_SHOW || ARG_ASSUME_YES )); then
        ERROR "The setup asks questions and needs a terminal."; return 1
    fi

    SECTION "PROGRAMS"
    for manager in "$@"; do
        _setup_check_program "$manager"
    done

    SECTION "AUTOMATIC CLEANING"
    # pacman needs root and therefore a pacman hook
    if [[ " $* " == *" pacman "* ]]; then
        _setup_enable_pacman || count_failed=$(( count_failed + 1 ))
    fi
    # The update run cleans all other managers
    if [[ "$*" != "pacman" ]]; then
        _setup_enable_update || count_failed=$(( count_failed + 1 ))
    fi

    _clean_print_automatic
    # Setup only prepares — the first cleaning is a separate decision
    INFO "Clean now with: lpex arch clean"
    (( count_failed == 0 ))
}

# --- _setup_check_program ---
# @desc_short  : Reports an installed program or offers to install a missing one.
# @usage       : _setup_check_program <manager>
# ==============================================================================
function _setup_check_program {
    local manager="$1"

    # pacman itself is always there, its cleaner is a package of its own
    if [[ "$manager" == "pacman" ]]; then
        _setup_require_paccache && OK "pacman (paccache)"
        return 0
    fi
    if type -P "$manager" >/dev/null; then
        OK "$manager"; return 0
    fi

    # Declining is fine, a missing manager has no growing cache
    lx cmd --run "${CMD_INSTALL_MANAGER[$manager]}" --confirm \
        --title "Install ${manager}?" --note "Not installed — answer no if you do not need it" || return 0
    # The question also returns 0 in show mode, so nothing is reported there
    type -P "$manager" >/dev/null && OK "${manager} installed"
    return 0
}

# --- _setup_require_paccache ---
# @desc_short  : True when paccache exists; offers to install it otherwise.
# @usage       : _setup_require_paccache
# ==============================================================================
function _setup_require_paccache {
    type -P paccache >/dev/null && return 0
    lx cmd --run "sudo pacman -S --needed pacman-contrib" --confirm \
        --title "Install pacman-contrib?" --note "Contains paccache, which cleans the pacman cache" || return 1
    # Show mode returns 0 without installing anything
    type -P paccache >/dev/null
}

# --- _setup_enable_pacman ---
# @desc_short  : Installs the pacman hook that cleans the pacman cache.
# @usage       : _setup_enable_pacman
# @notes       : A hook runs as root inside pacman — no sudo rule and no timer needed,
#                it also covers updates started without lpex.
# ==============================================================================
function _setup_enable_pacman {
    local file_tmp rc

    file_tmp=$(mktemp)
    printf '%s\n' "# Written by 'lpex arch clean --setup'" \
        "[Trigger]" "Operation = Install" "Operation = Upgrade" "Operation = Remove" "Type = Package" "Target = *" "" \
        "[Action]" "Description = Cleaning old versions from the package cache ..." "When = PostTransaction" "Depends = pacman-contrib" \
        "Exec = /bin/sh -c \"/usr/bin/paccache -qrk${COUNT_PACMAN_VERSIONS_KEEP} && /usr/bin/paccache -qruk0\"" > "$file_tmp"

    lx cmd --run "sudo install -Dm644 ${file_tmp} ${FILE_CLEAN_HOOK}" \
        --confirm --title "Clean the pacman cache after every pacman run" \
        --note "Keeps the ${COUNT_PACMAN_VERSIONS_KEEP} newest versions per package, drops uninstalled packages"
    rc=$?
    rm -f "$file_tmp"
    return "$rc"
}

# --- _setup_enable_update ---
# @desc_short  : Lets 'lpex arch update' clean the caches in the home afterwards.
# @usage       : _setup_enable_update
# ==============================================================================
function _setup_enable_update {
    lx cmd --run "touch ${FILE_ARCH_CLEAN_ENABLED}" \
        --confirm --title "Clean yay, npm, uv, pip and go after every 'lpex arch update'" \
        --note "Cleans a cache only above $(_clean_format_mb "$THRESHOLD_CLEAN_AUTO_MB"), also before the shutdown"
}
