// ==============================================================================
// @meta_name        : desktop/keyboard/KeyboardOverlay.qml
// @meta_author      : Florian Orzol
// @meta_version     : 1.1.0
// @meta_date        : 2026-12-28
//
// @desc_short       : Shows the key layout of the Moonlander, layer by layer.
// @desc_detailed    : Opened by SUPER + ALT + K on the focused monitor. Follows
// @desc_detailed    : the active layer of the keyboard live; digits, Tab, mouse
// @desc_detailed    : wheel or a click show any other layer.
//
// @req_modules      : KeyLabels.qml, watch_layer.py, update_layout.sh
// @notes            : layout.json is generated. It is renewed on opening when a
// @notes            : different revision has been flashed.
// @notes            : The overlay only takes the keyboard while it is focused, so
// @notes            : it can stay open next to other work. The shortcut closes it
// @notes            : from anywhere.
// @notes            : The arrow keys do not page: on this keyboard they live on a
// @notes            : layer of their own, so reaching for them switches the view.
// ==============================================================================

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: root

    // ==========================================================================
    // --- User Configuration ---
    // ==========================================================================

    readonly property int size_key_max: 112     // largest edge length of a key

    // ==========================================================================
    // --- State ---
    // ==========================================================================

    property bool is_open: false
    property var screen_target: null
    property var layout: null

    // Layer on display, and the one active on the keyboard (-1 = unknown).
    property int index_layer: 0
    property int index_live: -1

    readonly property var layers: layout ? layout.layers : []

    // Position [x, y, width, height] of every key in units, in Oryx order:
    // left half row by row, then the right half.
    readonly property var geometry: build_geometry()

    KeyLabels { id: labels }

    // Bound to SUPER + ALT + K in conf/binds.lua as "quickshell:keyboard".
    GlobalShortcut {
        name: "keyboard"
        description: "Toggle the keyboard layer overlay"
        onPressed: root.is_open ? root.is_open = false : root.open()
    }

    // The layout is reloaded as soon as the update script replaces it.
    FileView {
        id: file_layout
        path: Qt.resolvedUrl("layout.json").toString().replace("file://", "")
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.layout = JSON.parse(text())
    }

    // Reads the active layer, only while the overlay is open.
    Process {
        running: root.is_open
        command: [Quickshell.shellPath("keyboard/watch_layer.py")]
        stdout: SplitParser {
            onRead: line => {
                root.index_live = parseInt(line)
                root.index_layer = root.index_live
            }
        }
        onExited: root.index_live = -1
    }

    // Checks on opening whether another layout has been flashed.
    Process {
        id: process_update
        command: [Quickshell.shellPath("keyboard/update_layout.sh")]
        onExited: if (!root.layout) file_layout.reload()
    }

    // --- open ---
    // @desc_short       : Opens the overlay on the focused monitor.
    // @usage            : open()
    // ==========================================================================
    function open() {
        const monitor = Hyprland.focusedMonitor
        screen_target = Quickshell.screens.find(s => monitor && s.name === monitor.name) ?? Quickshell.screens[0]
        index_layer = 0
        process_update.running = true
        is_open = true
    }

    // --- page ---
    // @desc_short       : Shows the next or previous layer, wrapping around.
    // @usage            : page(1) / page(-1)
    // @parameter        : step | integer | 1 for next, -1 for previous.
    // ==========================================================================
    function page(step) {
        if (layers.length) index_layer = (index_layer + step + layers.length) % layers.length
    }

    // --- build_geometry ---
    // @desc_short       : Computes the key positions of the Moonlander.
    // @usage            : build_geometry()
    // @returns          : array | 72 entries [x, y, width, height].
    // ==========================================================================
    function build_geometry() {
        // Vertical offset of the columns, outer edge to thumb side.
        const stagger = [0.375, 0.375, 0.125, 0, 0.125, 0.25, 0.25]
        const left = []

        // Rows of 7, 7, 7, 6 and 5 keys.
        for (const [row, count] of [7, 7, 7, 6, 5].entries())
            for (let column = 0; column < count; column++) left.push([column, row + stagger[column], 1, 1])

        // Wide thumb key, then the three tall ones.
        left.push([5, 4.5, 2, 1], [5, 5.5, 1, 1.5], [6, 5.5, 1, 1.5], [7, 5.5, 1, 1.5])

        // The right half is the mirror image, but its rows still run left to right.
        const mirror = k => [17 - k[0] - k[2], k[1], k[2], k[3]]
        const right = []
        let index = 0
        for (const count of [7, 7, 7, 6, 5]) {
            right.push(...left.slice(index, index + count).map(mirror).reverse())
            index += count
        }
        right.push(mirror(left[32]), ...left.slice(33).map(mirror).reverse())
        return left.concat(right)
    }

    // ==========================================================================
    // --- Window ---
    // ==========================================================================

    LazyLoader {
        active: root.is_open

        PanelWindow {
            id: window
            screen: root.screen_target

            // Edge length of a key unit, so that 17 x 7 units plus header fit.
            readonly property real unit: Math.min(root.size_key_max, (width - 80) / 17, (height - 230) / 7.1)

            // Above everything, without reserving space. OnDemand: focused when it
            // opens, but other windows can take the keyboard back.
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "keyboard"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            color: "#e60c0a16"

            // The wheel pages; a click only focuses the overlay.
            MouseArea {
                anchors.fill: parent
                onWheel: event => root.page(event.angleDelta.y > 0 ? -1 : 1)
            }

            Item {
                id: keys
                anchors.fill: parent
                focus: true
                Keys.onPressed: event => {
                    // Digits jump to a layer directly, on the number pad as well.
                    const digit = event.key - Qt.Key_0
                    if (event.key === Qt.Key_Escape) root.is_open = false
                    else if (event.key === Qt.Key_Tab) root.page(1)
                    else if (event.key === Qt.Key_Backtab) root.page(-1)
                    else if (digit >= 0 && digit < Math.min(10, root.layers.length)) root.index_layer = digit
                }
            }

            Column {
                anchors.centerIn: parent
                spacing: 36

                // One tab per layer; a dot marks the one active on the keyboard.
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10

                    Repeater {
                        model: root.layers

                        Rectangle {
                            id: tab
                            required property var modelData
                            required property int index
                            readonly property bool is_shown: index === root.index_layer
                            width: caption.implicitWidth + 32; height: 40; radius: 20
                            color: is_shown ? "#80a98bff" : "#26ffffff"

                            Text {
                                id: caption
                                anchors.centerIn: parent
                                text: tab.index + "  " + tab.modelData.title + (tab.index === root.index_live ? "  ●" : "")
                                textFormat: Text.PlainText
                                color: tab.is_shown ? "#ffffff" : "#b9aedb"
                                font { pixelSize: 16; bold: tab.is_shown }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.index_layer = tab.index
                                onWheel: event => root.page(event.angleDelta.y > 0 ? -1 : 1)
                            }
                        }
                    }
                }

                // The keyboard itself.
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 17 * window.unit; height: 7.1 * window.unit

                    Repeater {
                        model: root.layers.length ? root.geometry.length : 0

                        Rectangle {
                            id: key
                            required property int index
                            readonly property var place: root.geometry[index]
                            readonly property var own: root.layers[root.index_layer].keys[index]

                            // Transparent keys act like the base layer; shown faded.
                            // Oryx stores them as keys without any action.
                            readonly property bool is_transparent: root.index_layer > 0 && !own.hold
                                && (!own.tap || own.tap.code === "KC_TRANSPARENT")
                            readonly property var source: is_transparent ? root.layers[0].keys[index] : own
                            readonly property string text_tap: source.label || labels.text(source.tap, root.layers)
                            readonly property string text_hold: labels.text(source.hold, root.layers)
                            readonly property bool is_used: text_tap !== "" || text_hold !== ""

                            // Keys without a light keep a neutral edge.
                            readonly property bool has_color: !!source.color && source.color !== "#000000"

                            x: place[0] * window.unit + 3; y: place[1] * window.unit + 3
                            width: place[2] * window.unit - 6; height: place[3] * window.unit - 6
                            radius: window.unit * 0.12
                            opacity: is_transparent ? 0.35 : 1
                            color: is_used ? "#2b2540" : "#12101c"
                            border { width: 2; color: is_used && has_color ? source.color : "#3a3452" }

                            // Main label; hold keys without a tap action use it too.
                            Text {
                                anchors {
                                    fill: parent; margins: 5
                                    bottomMargin: key.text_tap && key.text_hold ? parent.height * 0.32 : 5
                                }
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                // Single characters and function keys are set larger.
                                readonly property bool is_short: /^(.{1,2}|F\d+)$/.test(text)
                                text: key.text_tap || key.text_hold
                                textFormat: Text.PlainText
                                wrapMode: Text.WordWrap
                                fontSizeMode: Text.Fit
                                minimumPixelSize: 9
                                color: "#f1ecff"
                                font { pixelSize: Math.round(window.unit * (is_short ? 0.36 : 0.2)); bold: is_short }
                            }

                            // Second label for the hold action.
                            Text {
                                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 5 }
                                visible: key.text_tap !== "" && key.text_hold !== ""
                                horizontalAlignment: Text.AlignHCenter
                                text: key.text_hold
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: "#a99bd6"
                                font.pixelSize: Math.round(window.unit * 0.14)
                            }
                        }
                    }
                }

                // Usage hint, or the reason why nothing is shown.
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: !root.layout ? "Noch keine Belegung geladen – ist die Tastatur angeschlossen?"
                        : (root.index_live >= 0 ? "● folgt der Tastatur live" : "Tastatur nicht verbunden")
                          + "   ·   0–9, Tab oder Mausrad: Layer ansehen   ·   "
                          + (keys.Window.active ? "Esc oder Super+Alt+K" : "Super+Alt+K") + ": schließen   ·   blass = wie Basic"
                    color: "#8f83b8"
                    font.pixelSize: 15
                }
            }
        }
    }
}
