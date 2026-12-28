#!/bin/bash
# ==============================================================================
# @meta_name        : main.sh
# @meta_version     : 1.0.0
# @meta_date        : 2026-12-28
# @desc_short       : Entry point for 'lpex arch backup' — saves the settings of this PC.
# @notes            : Goes over SSH to host_1 because the share is not always mounted here.
#                     host_3 pulls the share at night, it never needs access to this PC.
# ==============================================================================

# ==============================================================================
# --- User Configuration ---
# ==============================================================================
SSH_BACKUP_TARGET="root@10.0.101.1"                                         # host that holds the share
PATH_BACKUP_TARGET="/zfs-pool-fast/data/homelab_monitoring/backup_desktop"  # readable for root only
COUNT_BACKUP_ARCHIVES_KEEP=7                                                # on the share; older versions are on host_3

# Relative to the home, missing entries are skipped
PATHS_BACKUP_HOME=(
    "Dokumente" ".local/share/lpex" ".local/state/lpex"
    ".config/hypr" ".config/fish" ".config/kitty" ".config/alacritty" ".config/nvim"
    ".config/ranger" ".config/waybar" ".config/tmux" ".config/btop" ".config/systemd"
    ".config/environment.d" ".config/mimeapps.list"
    ".claude/projects/-home-florian-Dokumente-manuals/memory"
)
# Readable without root
PATHS_BACKUP_SYSTEM=("etc/fstab" "etc/pacman.conf" "etc/pacman.d/hooks" "etc/mkinitcpio.conf")
# Secrets never leave this PC; mgit repositories have their own remotes
PATTERNS_BACKUP_EXCLUDE=("id_rsa*" "id_ed25519*" "id_ecdsa*" "*.pem" "*.key"
    ".local/state/lpex/data/ai/config.conf" ".local/state/lpex/data/mgit")

# ==============================================================================
# --- Script Internals ---
# ==============================================================================
PATH_BACKUP_UNITS="${HOME}/.config/systemd/user"                            # user units need no root
NAME_BACKUP_UNIT="lpex-arch-backup"                                         # base name of service and timer
SSH_BACKUP_OPTS=(-o BatchMode=yes -o ConnectTimeout=10)                     # never wait for a password

# --- extension_start ---
# @desc_short  : Routes to the requested action.
# ==============================================================================
function extension_start {
    # Saving is the default
    if   (( ARG_SETUP ));  then _backup_setup
    elif (( ARG_STATUS )); then _backup_status
    else                        _backup_run
    fi
}

# --- _backup_run ---
# @desc_short  : Packs the files, checks the archive for keys and stores it on the share.
# @usage       : _backup_run
# ==============================================================================
function _backup_run {
    local file_tmp name_archive rc path pattern
    local -a paths_home=() paths_system=() args_exclude=()

    # A missing program folder must not fail the whole run
    for path in "${PATHS_BACKUP_HOME[@]}";   do [[ -e "${HOME}/${path}" ]] && paths_home+=("$path"); done
    for path in "${PATHS_BACKUP_SYSTEM[@]}"; do [[ -r "/${path}" ]] && paths_system+=("$path"); done
    for pattern in "${PATTERNS_BACKUP_EXCLUDE[@]}"; do args_exclude+=("--exclude=${pattern}"); done

    # Part of the lpex data folder, so it ends up in the archive
    # (the path is only known here, not yet while this file is sourced)
    mkdir -p "$PATH_ARCH_DATA"
    pacman -Qqe > "${PATH_ARCH_DATA}/packages_explicit.txt" \
        || { ERROR "The package list could not be written."; return 1; }

    file_tmp=$(mktemp)
    name_archive="$(date '+%Y-%m-%d_%H-%M-%S')_desktop.tar.gz"
    tar -czf "$file_tmp" "${args_exclude[@]}" -C "$HOME" "${paths_home[@]}" -C / "${paths_system[@]}"
    rc=$?

    # 1 = a file changed while reading, normal on a running system
    if (( rc > 1 )); then
        rm -f "$file_tmp"
        ERROR "The archive could not be created (tar exit ${rc})."; return 1
    fi

    # The name patterns miss a key with an unusual file name
    if tar -xzOf "$file_tmp" | grep -qaE '^-----BEGIN [A-Z ]*PRIVATE KEY-----'; then
        rm -f "$file_tmp"
        ERROR "The archive contains a private key — nothing was saved. Extend PATTERNS_BACKUP_EXCLUDE."; return 1
    fi

    # Written under a temporary name first — a broken transfer never looks like a backup
    ssh "${SSH_BACKUP_OPTS[@]}" "$SSH_BACKUP_TARGET" "umask 077 && mkdir -p '${PATH_BACKUP_TARGET}' \
        && cat > '${PATH_BACKUP_TARGET}/.${name_archive}' && gzip -t '${PATH_BACKUP_TARGET}/.${name_archive}' \
        && mv '${PATH_BACKUP_TARGET}/.${name_archive}' '${PATH_BACKUP_TARGET}/${name_archive}' \
        && ls -1 '${PATH_BACKUP_TARGET}'/*_desktop.tar.gz | sort -r | tail -n +$(( COUNT_BACKUP_ARCHIVES_KEEP + 1 )) | xargs -r rm -f" < "$file_tmp"
    rc=$?

    # A failure makes the user unit fail, 'lpex arch state check' shows it
    if (( rc != 0 )); then
        rm -f "$file_tmp"
        ERROR "The archive could not be stored on ${SSH_BACKUP_TARGET}."; return 1
    fi
    OK "Saved: ${name_archive} ($(du -h "$file_tmp" | cut -f1))"
    rm -f "$file_tmp"
}

# --- _backup_setup ---
# @desc_short  : Installs and enables the daily user timer.
# @usage       : _backup_setup
# ==============================================================================
function _backup_setup {
    mkdir -p "$PATH_BACKUP_UNITS"
    printf '%s\n' "# Written by 'lpex arch backup --setup'" \
        "[Unit]" "Description=Save the settings of this PC to the share" "" \
        "[Service]" "Type=oneshot" "ExecStart=/usr/local/bin/lpex arch backup" "Nice=19" \
        "Restart=on-failure" "RestartSec=5min" > "${PATH_BACKUP_UNITS}/${NAME_BACKUP_UNIT}.service"
    # Persistent: a day the PC was off at that time is made up after the login
    printf '%s\n' "# Written by 'lpex arch backup --setup'" \
        "[Unit]" "Description=Save the settings of this PC every day" "" \
        "[Timer]" "OnCalendar=*-*-* 18:00" "RandomizedDelaySec=5min" "Persistent=true" "" \
        "[Install]" "WantedBy=timers.target" > "${PATH_BACKUP_UNITS}/${NAME_BACKUP_UNIT}.timer"

    systemctl --user daemon-reload && systemctl --user enable --now "${NAME_BACKUP_UNIT}.timer" \
        || { ERROR "The timer could not be enabled."; return 1; }
    OK "This PC is saved every day at 18:00, or after the next login."
}

# --- _backup_status ---
# @desc_short  : Lists the archives on the share and the state of the timer.
# @usage       : _backup_status
# ==============================================================================
function _backup_status {
    SECTION "SAVED ARCHIVES"
    ssh -n "${SSH_BACKUP_OPTS[@]}" "$SSH_BACKUP_TARGET" "ls -lh '${PATH_BACKUP_TARGET}'" \
        || { ERROR "${SSH_BACKUP_TARGET} is not reachable or nothing was saved yet."; return 1; }

    # Without the timer the archives only age
    if systemctl --user is-enabled --quiet "${NAME_BACKUP_UNIT}.timer"; then OK "Timer active: every day at 18:00"
    else WARN "No automatic backup — run 'lpex arch backup --setup'"; fi
}
