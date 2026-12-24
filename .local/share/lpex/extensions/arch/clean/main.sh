#!/bin/bash
# ==============================================================================
# @meta_name        : main.sh
# @meta_version     : 1.1.0
# @meta_date        : 2026-12-23
# @desc_short       : Entry point for 'lpex arch clean' — cleans the package caches.
# @notes            : pacman needs root and is cleaned by its own pacman hook,
#                     every other cache lies in the home and needs no password.
#                     cargo is left out: it removes unused cache files by itself.
# ==============================================================================

source "${PATH_EXTENSION}/_setup.sh"

# ==============================================================================
# --- User Configuration ---
# ==============================================================================
COUNT_PACMAN_VERSIONS_KEEP=2                                                # versions kept per package, pacman and yay (installed + previous)
THRESHOLD_CLEAN_AUTO_MB=2048                                                # --auto cleans a cache only above this size

# ==============================================================================
# --- Definitions per Manager ---
# ==============================================================================
CLEAN_MANAGERS=("pacman" "yay" "npm" "uv" "pip" "go")                       # display and run order

# Cache folders, space separated when there are several
declare -gA PATHS_CLEAN_CACHE=(
    [pacman]="/var/cache/pacman/pkg"
    [yay]="${HOME}/.cache/yay"
    [npm]="${HOME}/.npm/_cacache"
    [uv]="${HOME}/.cache/uv"
    [pip]="${HOME}/.cache/pip"
    [go]="${HOME}/.cache/go-build ${HOME}/go/pkg/mod"
)

# yay can only delete everything ('yay -Sc'), so paccache cleans its folders as well.
# git clean then removes old source downloads, but neither packages nor build files;
# the .git test keeps it from touching a repository further up.
CMD_CLEAN_YAY="paccache -rk${COUNT_PACMAN_VERSIONS_KEEP} \$(printf -- '-c %s ' ~/.cache/yay/*/)"
CMD_CLEAN_YAY+=" && paccache -ruk0 \$(printf -- '-c %s ' ~/.cache/yay/*/)"
CMD_CLEAN_YAY+=" && for path in ~/.cache/yay/*/; do [[ ! -d \$path/.git ]] || git -C \$path clean -fxq -e '*.pkg.tar.*'; done"

# The manager's own command where it has a suitable one
declare -gA CMD_CLEAN_MANAGER=(
    [pacman]="sudo paccache -rk${COUNT_PACMAN_VERSIONS_KEEP} && sudo paccache -ruk0"
    [yay]="$CMD_CLEAN_YAY"
    [npm]="npm cache clean --force"
    [uv]="uv cache prune"
    [pip]="pip cache purge"
    [go]="go clean -cache -modcache"
)

# Shown below the command before the question
declare -gA NOTE_CLEAN_MANAGER=(
    [pacman]="Keeps the ${COUNT_PACMAN_VERSIONS_KEEP} newest versions per package, drops uninstalled packages"
    [yay]="Keeps the ${COUNT_PACMAN_VERSIONS_KEEP} newest versions per package, drops uninstalled packages and source downloads"
    [npm]="Deletes the download cache, installed node packages stay"
    [uv]="Deletes unused entries only, may free little"
    [pip]="Deletes the download cache, installed python packages stay"
    [go]="Deletes downloaded modules and build results"
)

# A running install must not lose its files — matched against the full command line
declare -gA PATTERN_CLEAN_BUSY=(
    [pacman]='^(sudo )?(/usr/bin/)?pacman '
    [yay]='^(/usr/bin/)?yay( |$)'
    [npm]='^npm (i|install|ci|update)( |$)'
    [uv]='^(/usr/bin/)?uv (sync|pip|tool|add|run)( |$)'
    [pip]='pip3? install'
    [go]='^(/usr/bin/)?go (build|install|get|mod|run|test)( |$)'
)

# --- extension_start ---
# @desc_short  : Selects the managers and routes to the requested action.
# ==============================================================================
function extension_start {
    local -a managers=()
    local manager

    # A typo in --only must not end in a silent run without any effect
    for manager in "${ARG_ONLY[@]}"; do
        [[ " ${CLEAN_MANAGERS[*]} " == *" ${manager} "* ]] \
            || { ERROR "Unknown package manager '${manager}' — available: ${CLEAN_MANAGERS[*]}"; return 1; }
    done

    # --only narrows the run, the order always stays the configured one
    for manager in "${CLEAN_MANAGERS[@]}"; do
        if (( ${#ARG_ONLY[@]} == 0 )) || [[ " ${ARG_ONLY[*]} " == *" ${manager} "* ]]; then
            managers+=("$manager")
        fi
    done

    # Route to the selected action — cleaning with questions is the default
    if   (( ARG_SETUP ));  then _clean_setup "${managers[@]}"
    elif (( ARG_STATUS )); then _clean_print_overview "${managers[@]}"; _clean_print_automatic
    elif (( ARG_AUTO ));   then _clean_action_auto "${managers[@]}"
    else                        _clean_action_ask "${managers[@]}"
    fi
}

# --- _clean_action_ask ---
# @desc_short  : Shows the sizes and asks before every single cache.
# @usage       : _clean_action_ask <manager...>
# ==============================================================================
function _clean_action_ask {
    local manager size_before size_after total_freed=0

    # Without a terminal the empty answer would count as yes
    if [[ ! -t 0 ]] && ! (( ARG_ONLY_SHOW || ARG_ASSUME_YES )); then
        ERROR "No terminal for the questions — use --auto, or 'lpex -y arch clean'."; return 1
    fi

    _clean_print_overview "$@"

    for manager in "$@"; do
        size_before=$(_clean_size_mb "$manager")
        # Nothing cached or manager not installed — no question needed
        (( size_before > 0 )) && _clean_is_available "$manager" || continue

        # Deleting under a running install would break it
        if _clean_is_busy "$manager"; then
            WARN "${manager} is running right now — skipped."; continue
        fi

        lx cmd --run "${CMD_CLEAN_MANAGER[$manager]}" --confirm \
            --title "Clean ${manager} ($(_clean_format_mb "$size_before"))" \
            --note "${NOTE_CLEAN_MANAGER[$manager]}" --no-error-msg
        # A declined question returns 1 like a failure — the size tells what happened
        size_after=$(_clean_size_mb "$manager")
        total_freed=$(( total_freed + size_before - size_after ))
    done

    # Show mode has deleted nothing, a result would be misleading
    (( ARG_ONLY_SHOW )) && return 0
    SECTION "RESULT"
    OK "Caches are $(_clean_format_mb "$total_freed") smaller."
    _clean_print_automatic
}

# --- _clean_action_auto ---
# @desc_short  : Cleans every user cache above the threshold without questions.
# @usage       : _clean_action_auto <manager...>
# @notes       : A failure returns 1 — 'lpex arch update' records it and it shows up
#                as a red flag in 'lpex arch state check'.
# ==============================================================================
function _clean_action_auto {
    local manager size_before size_after count_failed=0

    for manager in "$@"; do
        # Needs root — the pacman hook does this one
        [[ "$manager" == "pacman" ]] && continue
        _clean_is_available "$manager" || continue

        size_before=$(_clean_size_mb "$manager")
        # A small cache is useful, it saves downloads
        if (( size_before < THRESHOLD_CLEAN_AUTO_MB )); then
            INFO "${manager}: $(_clean_format_mb "$size_before") — below the threshold, kept."; continue
        fi
        # The next update run gets it
        if _clean_is_busy "$manager"; then
            WARN "${manager} is running right now — skipped."; continue
        fi

        # The exit code decides, one failed manager does not stop the others
        if lx cmd --run "${CMD_CLEAN_MANAGER[$manager]}" --quiet; then
            size_after=$(_clean_size_mb "$manager")
            OK "${manager}: $(_clean_format_mb "$size_before") → $(_clean_format_mb "$size_after")"
        else
            ERROR "${manager}: '${CMD_CLEAN_MANAGER[$manager]}' failed."
            count_failed=$(( count_failed + 1 ))
        fi
    done

    (( count_failed == 0 ))
}

# --- _clean_is_available ---
# @desc_short  : True when the program that cleans the cache is installed.
# @usage       : _clean_is_available <manager>
# ==============================================================================
function _clean_is_available {
    local manager="$1"
    # pacman is cleaned by paccache from pacman-contrib
    if [[ "$manager" == "pacman" ]]; then
        _setup_require_paccache
        return $?
    fi
    # yay is cleaned by paccache too — no question here, the update run may have no terminal
    if [[ "$manager" == "yay" ]] && ! type -P paccache >/dev/null; then
        WARN "yay: paccache is missing — run 'lpex arch clean --setup'"
        return 1
    fi
    type -P "$manager" >/dev/null
}

# --- _clean_is_busy ---
# @desc_short  : True while the manager is installing something.
# @usage       : _clean_is_busy <manager>
# ==============================================================================
function _clean_is_busy {
    local manager="$1"
    pgrep -f -- "${PATTERN_CLEAN_BUSY[$manager]}" >/dev/null
}

# --- _clean_size_mb ---
# @desc_short  : Prints the size of all cache folders of a manager in MB.
# @usage       : _clean_size_mb <manager>
# ==============================================================================
function _clean_size_mb {
    local manager="$1"
    # Unquoted on purpose: go has two folders; missing ones count as 0
    du -smc ${PATHS_CLEAN_CACHE[$manager]} 2>/dev/null | awk 'END { print $1 + 0 }'
}

# --- _clean_format_mb ---
# @desc_short  : Prints MB as readable size, GB from 1024 MB on.
# @usage       : _clean_format_mb <mb>
# ==============================================================================
function _clean_format_mb {
    local size_mb="$1"
    # LC_ALL=C keeps the decimal point independent of the system language
    LC_ALL=C awk -v mb="$size_mb" 'BEGIN { if (mb >= 1024) printf "%.1f GB", mb / 1024; else printf "%d MB", mb }'
}

# --- _clean_print_overview ---
# @desc_short  : Prints one line per manager with its cache size.
# @usage       : _clean_print_overview <manager...>
# ==============================================================================
function _clean_print_overview {
    local manager size_mb total_mb=0 note

    SECTION "PACKAGE CACHES"
    for manager in "$@"; do
        size_mb=$(_clean_size_mb "$manager")
        total_mb=$(( total_mb + size_mb ))
        note=""
        # A leftover cache of a missing manager cannot be cleaned by its own command
        [[ "$manager" == "pacman" ]] || type -P "$manager" >/dev/null || note="not installed"
        printf '  %-8s %10s  %b%s%b\n' "$manager" "$(_clean_format_mb "$size_mb")" "$FONT_GRAY" "$note" "$FONT_RESET"
    done
    printf '  %b%-8s %10s%b\n' "$FONT_BOLD" "total" "$(_clean_format_mb "$total_mb")" "$FONT_RESET"
}

# --- _clean_print_automatic ---
# @desc_short  : Prints whether the automatic cleaning is active.
# @usage       : _clean_print_automatic
# ==============================================================================
function _clean_print_automatic {
    echo
    # pacman hook: pacman cache
    if [[ -f "$FILE_CLEAN_HOOK" ]]; then OK "pacman: cleaned after every pacman run"
    else WARN "pacman: no automatic cleaning — run 'lpex arch clean --setup'"; fi
    # Update run: all other caches
    if [[ -f "$FILE_ARCH_CLEAN_ENABLED" ]]; then
        OK "others: cleaned after 'lpex arch update', above $(_clean_format_mb "$THRESHOLD_CLEAN_AUTO_MB")"
    else WARN "others: no automatic cleaning — run 'lpex arch clean --setup'"; fi
}
