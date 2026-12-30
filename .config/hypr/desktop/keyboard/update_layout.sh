#!/bin/bash
# ==============================================================================
# @usage            : update_layout.sh [--force]
# @example          : update_layout.sh --force
#
# @meta_name        : desktop/keyboard/update_layout.sh
# @meta_author      : Florian Orzol
# @meta_version     : 1.0.0
# @meta_date        : 2026-12-28
#
# @desc_short       : Downloads the key layout that is flashed on the keyboard.
# @desc_detailed    : The keyboard reports its Oryx layout and revision as USB
# @desc_detailed    : serial number. Without --force the layout is only fetched
# @desc_detailed    : if that revision differs from the stored one.
#
# @req_packages     : curl, jq
# @notes            : Only the layout ID is sent to oryx.zsa.io.
# ==============================================================================

# Abort on errors, also inside pipelines, so a broken download changes nothing.
set -euo pipefail

# ==============================================================================
# --- Script Internals ---
# ==============================================================================

URL_API="https://oryx.zsa.io/graphql"
ID_VENDOR_ZSA="3297"
FILE_LAYOUT_JSON="$(dirname "$(realpath "$0")")/layout.json"

# GraphQL query for exactly one revision of one layout.
QUERY='query($h:String!,$r:String!){layout(hashId:$h,geometry:"moonlander",revisionId:$r){title revision{createdAt layers{title position keys}}}}'

# --- read_serial ---
# @desc_short       : Prints the serial number "<layout>/<revision>".
# @usage            : read_serial
# ==============================================================================
function read_serial {
    local file_vendor
    for file_vendor in /sys/bus/usb/devices/*/idVendor; do
        # The first ZSA device wins; there is normally only one.
        if [[ "$(<"$file_vendor")" == "$ID_VENDOR_ZSA" ]]; then
            cat "${file_vendor%idVendor}serial"
            return 0
        fi
    done

    # No keyboard connected.
    echo "no ZSA keyboard found" >&2
    return 1
}

# ==============================================================================
# --- Main ---
# ==============================================================================

serial="$(read_serial)"

# Firmware built outside of Oryx carries no layout ID.
if [[ ! "$serial" =~ ^[A-Za-z0-9]+/[A-Za-z0-9]+$ ]]; then
    echo "serial '$serial' is no Oryx layout" >&2
    exit 1
fi

# Nothing to do if this revision is already stored.
if [[ "${1:-}" != "--force" && -f "$FILE_LAYOUT_JSON" ]] \
    && [[ "$(jq -r '.serial' "$FILE_LAYOUT_JSON")" == "$serial" ]]; then
    exit 0
fi

# Split the serial into layout and revision and build the request.
request="$(jq -n --arg q "$QUERY" --arg h "${serial%/*}" --arg r "${serial#*/}" \
    '{query: $q, variables: {h: $h, r: $r}}')"

# Write to a temporary file first, so the overlay never reads half a layout.
file_temp="$(mktemp "${FILE_LAYOUT_JSON}.XXXXXX")"
trap 'rm -f "$file_temp"' EXIT

# Keep only what the overlay draws; -e fails if the answer holds no layers.
curl --silent --show-error --fail --max-time 15 --json "$request" "$URL_API" \
    | jq -e --arg serial "$serial" '
        def action: if . == null then null
            else {code, layer, modifier, modifiers: ((.modifiers // {}) | with_entries(select(.value)) | keys)} end;
        .data.layout | {
            serial: $serial,
            title,
            created: .revision.createdAt,
            layers: [.revision.layers | sort_by(.position)[] | {
                title,
                keys: [.keys[] | {
                    tap: (.tap | action), hold: (.hold | action),
                    label: .customLabel, color: .glowColor
                }]
            }]
        }' > "$file_temp"

# Replace the old layout in one step; the overlay reloads it on its own.
mv "$file_temp" "$FILE_LAYOUT_JSON"
echo "layout updated to $serial"
