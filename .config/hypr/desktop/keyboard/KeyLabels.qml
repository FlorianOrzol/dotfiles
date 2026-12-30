// ==============================================================================
// @meta_name        : desktop/keyboard/KeyLabels.qml
// @meta_author      : Florian Orzol
// @meta_version     : 1.0.0
// @meta_date        : 2026-12-28
//
// @desc_short       : Translates Oryx key codes into short readable labels.
// @desc_detailed    : Labels show what a key types with the German system layout.
//
// @exports          : text(action, layers)
// @notes            : KC_Y and KC_Z name positions of the US layout and are
// @notes            : therefore swapped; DE_Y and DE_Z are already German.
// ==============================================================================

import QtQuick

QtObject {
    // Codes whose name does not say what they do.
    readonly property var labels: ({
        KC_ESCAPE: "Esc", KC_TAB: "Tab", KC_DELETE: "Entf", KC_BSPC: "⌫", KC_ENTER: "Enter", KC_SPACE: "Leer",
        KC_LEFT: "←", KC_RIGHT: "→", KC_UP: "↑", KC_DOWN: "↓",
        KC_HOME: "Pos1", KC_END: "Ende", KC_PAGE_UP: "Bild ↑", KC_PGDN: "Bild ↓", KC_PSCR: "Druck", KC_NUM: "Num",
        KC_LEFT_SHIFT: "Shift", KC_RIGHT_SHIFT: "Shift", KC_LEFT_CTRL: "Strg", KC_RIGHT_CTRL: "Strg",
        KC_LEFT_ALT: "Alt", KC_RIGHT_ALT: "AltGr", KC_LEFT_GUI: "Super", KC_RIGHT_GUI: "Super",
        KC_COMMA: ",", KC_DOT: ".", KC_Y: "Z", KC_Z: "Y",
        KC_AUDIO_MUTE: "Mute", KC_AUDIO_VOL_UP: "Vol +", KC_AUDIO_VOL_DOWN: "Vol −",
        KC_SYSTEM_SLEEP: "Standby", MAC_MISSION_CONTROL: "Mission Control",
        DE_PLUS: "+", DE_MINS: "-", DE_PARA: "§", DE_AT: "@", DE_DLR: "$", DE_EURO: "€", DE_QUOT: "'", DE_DQOT: "\"",
        DE_AE: "Ä", DE_OE: "Ö", DE_UE: "Ü", DE_SS: "ß", DE_AMPR: "&", DE_PIPE: "|", DE_TILD: "~",
        DE_LESS: "<", DE_MORE: ">", DE_LCBR: "{", DE_RCBR: "}", DE_LBRC: "[", DE_RBRC: "]", DE_LPRN: "(", DE_RPRN: ")",
        DE_SLSH: "/", DE_BSLS: "\\", DE_GRV: "`", DE_ACUT: "´", DE_PERC: "%", DE_CIRC: "^", DE_QST: "?", DE_EXLM: "!",
        DE_EQL: "=", DE_ASTR: "*", DE_HASH: "#",
        CW_TOGG: "Caps Word", QK_BOOT: "Flash-Modus", EE_CLR: "Reset", MAGIC_TOGGLE_NKRO: "NKRO",
        QK_DYNAMIC_TAPPING_TERM_PRINT: "Tapping Term",
        AS_UP: "Auto-shift +", AS_DOWN: "Auto-shift −", AS_ON: "Auto-shift an", AS_OFF: "Auto-shift aus",
        AS_TOGG: "Auto-shift", AS_RPT: "Auto-shift Repeat",
        RGB: "Farbe", RGB_TOG: "Licht an/aus", RGB_MODE_FORWARD: "Effekt", RGB_SLD: "Licht fest",
        RGB_SPI: "Tempo +", RGB_SPD: "Tempo −", RGB_VAI: "Heller", RGB_VAD: "Dunkler",
        RGB_HUI: "Farbton +", RGB_HUD: "Farbton −", RGB_SAI: "Sättigung +", RGB_SAD: "Sättigung −"
    })

    // Modifiers in the order they are usually written.
    readonly property var modifiers: [
        ["leftGui", "Super"], ["rightGui", "Super"], ["leftCtrl", "Strg"], ["rightCtrl", "Strg"],
        ["leftAlt", "Alt"], ["rightAlt", "AltGr"], ["leftShift", "Shift"], ["rightShift", "Shift"]
    ]

    // --- text ---
    // @desc_short       : Builds the label of a tap or hold action.
    // @usage            : text(key.tap, layers)
    // @parameter        : action | object|null | { code, layer, modifiers }.
    // @parameter        : layers | array       | All layers, for their titles.
    // @returns          : string | Empty when the key does nothing.
    // ==========================================================================
    function text(action, layers) {
        // Unassigned and transparent keys have no label of their own.
        if (!action || action.code === "KC_NO" || action.code === "KC_TRANSPARENT") return ""

        // Keys that lead to another layer show its title.
        if (action.layer !== null) return "▸ " + (layers[action.layer]?.title ?? action.layer)

        // One shot modifier: applies to the next key only.
        if (action.code === "OSM") return "Shift (1×)"

        // Unknown codes fall back to their name without prefix.
        const label = labels[action.code] ?? action.code.replace(/^(KC_KP_|KC_|DE_)/, "")
        const prefix = modifiers.filter(m => action.modifiers.includes(m[0])).map(m => m[1])
        return prefix.concat(label).join(" ")
    }
}
