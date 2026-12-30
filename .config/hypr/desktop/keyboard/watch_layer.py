#!/usr/bin/env python3
# ==============================================================================
# @usage            : watch_layer.py
#
# @meta_name        : desktop/keyboard/watch_layer.py
# @meta_author      : Florian Orzol
# @meta_version     : 1.0.0
# @meta_date        : 2026-12-28
#
# @desc_short       : Prints the active layer number of a ZSA keyboard.
# @desc_detailed    : Connects through the raw HID interface of the firmware and
# @desc_detailed    : writes one line per layer change, until it is terminated.
#
# @notes            : Once connected, the keyboard also reports the position of
# @notes            : every pressed key. These events are dropped unread; run this
# @notes            : script only while the layer overlay is open.
# @notes            : Protocol: github.com/zsa/qmk_modules, oryx/oryx.h
# ==============================================================================

import glob
import sys

# ==============================================================================
# --- Script Internals ---
# ==============================================================================

# USB vendor of ZSA as written in the HID uevent file.
ID_VENDOR = ":00003297:"

# Report descriptor prefix of the raw HID interface (usage page 0xFF60).
DESCRIPTOR_RAW = bytes.fromhex("0660ff")

SIZE_PACKET = 32
CMD_PAIRING_INIT = 0x01
EVT_LAYER = 0x05


# --- find_device ---
# @desc_short       : Finds the raw HID interface of the keyboard.
# @usage            : find_device()
# @returns          : str | Device path, or None without a keyboard.
# ==============================================================================
def find_device():
    for path_sys in sorted(glob.glob("/sys/class/hidraw/hidraw*")):
        # Skip devices of other vendors.
        with open(path_sys + "/device/uevent") as file:
            if ID_VENDOR not in file.read():
                continue

        # Of the keyboard's interfaces only the raw one speaks the protocol.
        with open(path_sys + "/device/report_descriptor", "rb") as file:
            if file.read(3) == DESCRIPTOR_RAW:
                return "/dev/" + path_sys.rsplit("/", 1)[1]

    return None


# ==============================================================================
# --- Main ---
# ==============================================================================

file_device = find_device()

# Without a keyboard the overlay still works, just without live switching.
if not file_device:
    sys.exit("no ZSA keyboard found")

with open(file_device, "r+b", buffering=0) as device:
    # Leading zero = report ID; the keyboard answers with its current layer.
    device.write(bytes([0, CMD_PAIRING_INIT]) + bytes(SIZE_PACKET - 1))

    while packet := device.read(SIZE_PACKET):
        # Only layer changes matter, everything else is dropped.
        if packet[0] == EVT_LAYER:
            print(packet[1], flush=True)
