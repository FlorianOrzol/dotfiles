// ==============================================================================
// @meta_name        : desktop/volume/VolumePopup.qml
// @meta_author      : Florian Orzol
// @meta_version     : 1.0.0
// @meta_date        : 2026-12-28
//
// @desc_short       : Volume popup at the bottom center of the focused monitor.
// @desc_detailed    : Listens to PipeWire instead of the keybinds, so it also
// @desc_detailed    : appears when another program changes the volume.
//
// @notes            : The window only exists while the popup is visible.
// ==============================================================================

import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Wayland

Scope {
    id: root

    // ==========================================================================
    // --- User Configuration ---
    // ==========================================================================

    readonly property int time_visible: 2000    // ms until the popup fades out
    readonly property int time_fade: 180        // ms of the fade itself
    readonly property int margin_bottom: 70     // distance to the lower screen edge

    // ==========================================================================
    // --- State ---
    // ==========================================================================

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var audio: sink && sink.ready ? sink.audio : null
    readonly property real volume: audio ? audio.volume : 0
    readonly property bool is_muted: audio ? audio.muted : false

    property var screen_popup: null
    property bool is_shown: false

    // False while a device connects, because its first values are no change.
    property bool is_armed: false

    // PipeWire only delivers live values for tracked nodes.
    PwObjectTracker { objects: [root.sink] }

    // Ignore the initial values of a new output device.
    onAudioChanged: {
        is_armed = false
        timer_arm.restart()
    }
    onVolumeChanged: show()
    onIs_mutedChanged: show()

    // --- show ---
    // @desc_short       : Shows the popup on the focused monitor.
    // @usage            : show()
    // ==========================================================================
    function show() {
        // Skip values that merely belong to a device being connected.
        if (!is_armed || !audio) return

        // Pick the screen anew every time, the focus may have moved.
        const monitor = Hyprland.focusedMonitor
        screen_popup = Quickshell.screens.find(s => monitor && s.name === monitor.name) ?? Quickshell.screens[0]

        // Every further change extends the display time.
        is_shown = true
        timer_hide.restart()
    }

    // Accept changes as soon as the device has settled.
    Timer {
        id: timer_arm
        interval: 500
        running: true
        onTriggered: root.is_armed = true
    }

    // Fade out after the display time.
    Timer {
        id: timer_hide
        interval: root.time_visible
        onTriggered: root.is_shown = false
    }

    // ==========================================================================
    // --- Popup ---
    // ==========================================================================

    PanelWindow {
        screen: root.screen_popup

        // Keep the window until the fade has finished.
        visible: root.screen_popup !== null && (root.is_shown || box.opacity > 0)

        // Above everything, even fullscreen windows, without reserving space.
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "volume"
        exclusionMode: ExclusionMode.Ignore
        anchors.bottom: true
        margins.bottom: root.margin_bottom
        implicitWidth: 340
        implicitHeight: 64
        color: "transparent"

        // An empty input region lets every click pass through.
        mask: Region {}

        Rectangle {
            id: box
            anchors.fill: parent
            radius: height / 2
            color: "#e6141020"
            border { width: 1.5; color: root.is_muted ? "#80ff7a8a" : "#80a98bff" }
            opacity: root.is_shown ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: root.time_fade } }

            // Speaker symbol with waves, or a cross while muted.
            Shape {
                id: symbol
                x: 24; width: 28; height: 24
                anchors.verticalCenter: parent.verticalCenter
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeWidth: -1
                    fillColor: "#ece6ff"
                    PathSvg { path: "M0 8 H5 L12 2 V22 L5 16 H0 Z" }
                }
                ShapePath {
                    strokeColor: root.is_muted ? "#ff7a8a" : "#ece6ff"
                    strokeWidth: 2; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathSvg {
                        // No waves at 0 %, one below 50 %, two above.
                        path: root.is_muted ? "M17 8 L25 16 M25 8 L17 16"
                            : root.volume < 0.005 ? "M0 0"
                            : root.volume < 0.5 ? "M16 8 Q19 12 16 16"
                            : "M16 8 Q19 12 16 16 M20 4 Q26 12 20 20"
                    }
                }
            }

            // Track with the level; values above 100 % fill it completely.
            Rectangle {
                anchors { left: symbol.right; right: label.left; leftMargin: 16; rightMargin: 10; verticalCenter: parent.verticalCenter }
                height: 8; radius: 4
                color: "#33ffffff"

                Rectangle {
                    width: parent.width * Math.min(1, root.volume)
                    height: parent.height; radius: 4
                    color: root.is_muted ? "#7d768f" : "#a98bff"
                    Behavior on width { NumberAnimation { duration: 90 } }
                }
            }

            // Level in percent, or the mute state.
            Text {
                id: label
                width: 58
                anchors { right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter }
                horizontalAlignment: Text.AlignRight
                text: root.is_muted ? "stumm" : Math.round(root.volume * 100) + " %"
                color: root.is_muted ? "#ff7a8a" : "#ece6ff"
                font { pixelSize: 17; bold: true }
            }
        }
    }
}
