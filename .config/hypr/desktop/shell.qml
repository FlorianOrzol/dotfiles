// ==============================================================================
// @usage            : quickshell -p ~/.config/hypr/desktop
//
// @meta_name        : desktop/shell.qml
// @meta_author      : Florian Orzol
// @meta_version     : 1.0.0
// @meta_date        : 2026-12-28
//
// @desc_short       : Entry point of all desktop elements.
// @desc_detailed    : Loads every element into one process, because each
// @desc_detailed    : quickshell process costs about 150 MB of memory.
//
// @req_modules      : ufo/UfoFlight.qml, volume/VolumePopup.qml
// @notes            : Comment out a line below to switch an element off. Saving
// @notes            : this file reloads everything at once.
// ==============================================================================

import Quickshell
import "ufo"
import "volume"

ShellRoot {
    // UFO that follows the focused monitor.
    UfoFlight {}

    // Popup shown when the volume changes.
    VolumePopup {}
}
