// ==============================================================================
// @meta_name        : desktop/ufo/UfoFlight.qml
// @meta_author      : Florian Orzol
// @meta_version     : 1.1.0
// @meta_date        : 2026-12-28
//
// @desc_short       : A small UFO that follows the focused monitor.
// @desc_detailed    : It hovers in the center of an empty workspace. If windows
// @desc_detailed    : are open, it peeks over their top edge instead. It is drawn
// @desc_detailed    : between wallpaper and windows and ignores the mouse.
//
// @req_modules      : Ufo.qml
// @notes            : The position is global (Hyprland layout coordinates); each
// @notes            : monitor only shows the part that lies on it.
// @notes            : After time_awake the UFO falls asleep and nothing is
// @notes            : redrawn until the next flight.
// ==============================================================================

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

Scope {
    id: root

    // ==========================================================================
    // --- User Configuration ---
    // ==========================================================================

    readonly property real scale_peek: 1.0       // size when peeking over windows
    readonly property real scale_center: 1.5    // size in the center of an empty workspace
    readonly property real speed_follow: 2.6    // higher = faster flight
    readonly property real time_awake: 8        // seconds of hovering before it falls asleep
    readonly property int time_debounce: 250    // ms the focus has to stay before it takes off

    // ==========================================================================
    // --- State ---
    // ==========================================================================

    readonly property int width_ufo: 132
    readonly property int height_ufo: 84

    // Center of the UFO, its velocity, and the point it is pulled towards.
    property real pos_x: 0
    property real pos_y: 0
    property real speed_x: 0
    property real speed_y: 0
    property real aim_x: 0
    property real aim_y: 0

    // Destination of the current flight.
    property real target_x: 0
    property real target_y: 0
    property real target_scale: scale_peek
    property string name_monitor_target: ""

    property real scale_now: scale_peek
    property real tilt: 0
    property real time_total: 0
    property real time_hover: 0
    property bool is_placed: false
    property bool is_flying: false
    property bool is_awake: true

    // Hovering fades out during the last two seconds before sleeping.
    readonly property real bob: 7 * Math.sin(time_total * 2.1)
        * Math.max(0, Math.min(1, (time_awake - time_hover) / 2)) * (is_centered ? 1 : 0.25)

    // ==========================================================================
    // --- Focus Tracking ---
    // ==========================================================================

    readonly property var monitor_focused: Hyprland.focusedMonitor
    readonly property var workspace_focused: monitor_focused ? monitor_focused.activeWorkspace : null
    readonly property int count_windows: workspace_focused ? workspace_focused.toplevels.values.length : 0
    property bool is_centered: false

    // Any of these changes may move the destination.
    onMonitor_focusedChanged: timer_debounce.restart()
    onWorkspace_focusedChanged: timer_debounce.restart()
    onCount_windowsChanged: timer_debounce.restart()
    Component.onCompleted: timer_debounce.restart()

    // Wait briefly, so crossing a monitor with the mouse does not cause a flight.
    Timer {
        id: timer_debounce
        interval: root.time_debounce
        onTriggered: root.update_target()
    }

    // --- update_target ---
    // @desc_short       : Computes the destination and takes off if it changed.
    // @usage            : update_target()
    // ==========================================================================
    function update_target() {
        // Without a focused monitor there is no destination.
        if (!monitor_focused) return

        // Find the screen that belongs to the focused monitor.
        const screen = Quickshell.screens.find(s => s.name === monitor_focused.name)
        if (!screen) return

        // Center on an empty workspace, otherwise look over the top window edge.
        const is_empty = count_windows === 0
        const scale_new = is_empty ? scale_center : scale_peek
        const x_new = screen.x + screen.width / 2
        const y_new = is_empty ? screen.y + screen.height / 2
                               : screen.y + height_ufo * scale_new / 2 + 2

        // Already there: stay asleep.
        if (is_placed && x_new === target_x && y_new === target_y) return

        name_monitor_target = screen.name
        target_x = x_new
        target_y = y_new
        target_scale = scale_new
        is_centered = is_empty

        // The very first time it simply appears at its destination.
        if (!is_placed) {
            pos_x = aim_x = x_new
            pos_y = aim_y = y_new
            scale_now = scale_new
            is_placed = true
        }

        // Wake up and take off.
        time_hover = 0
        is_flying = true
        is_awake = true
    }

    // ==========================================================================
    // --- Flight ---
    // ==========================================================================

    // Drives the flight; stopped completely while the UFO sleeps.
    Timer {
        interval: 16
        repeat: true
        running: root.is_placed && root.is_awake
        property real time_last: 0
        onRunningChanged: time_last = Date.now()
        onTriggered: {
            // Limit the step, so a stalled session does not cause a jump.
            const now = Date.now()
            const step = Math.min(0.04, (now - time_last) / 1000)
            time_last = now
            root.fly(step)
        }
    }

    // --- fly ---
    // @desc_short       : Advances the flight by one time step.
    // @usage            : fly(step)
    // @parameter        : step | real | Elapsed time in seconds.
    // ==========================================================================
    function fly(step) {
        time_total += step

        // The aim glides to the target first, which makes the take-off soft.
        const ratio_aim = 1 - Math.exp(-speed_follow * step)
        aim_x += (target_x - aim_x) * ratio_aim
        aim_y += (target_y - aim_y) * ratio_aim

        // A critically damped spring pulls the UFO behind the aim.
        const stiffness = speed_follow * 1.8
        speed_x += (stiffness * stiffness * (aim_x - pos_x) - 2 * stiffness * speed_x) * step
        speed_y += (stiffness * stiffness * (aim_y - pos_y) - 2 * stiffness * speed_y) * step
        pos_x += speed_x * step
        pos_y += speed_y * step

        // Grow or shrink on the way and lean into the direction of flight.
        scale_now += (target_scale - scale_now) * ratio_aim
        tilt = Math.max(-20, Math.min(20, speed_x / 90))

        // Arrived as soon as it is close and slow.
        const distance = Math.hypot(target_x - pos_x, target_y - pos_y)
        if (is_flying && distance < 1 && Math.hypot(speed_x, speed_y) < 4) is_flying = false

        // Hover for a while, then sleep.
        if (!is_flying) time_hover += step
        if (time_hover >= time_awake) is_awake = false
    }

    // ==========================================================================
    // --- Windows ---
    // One transparent window per monitor, mapped only while it is needed.
    // ==========================================================================

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: window
            required property var modelData
            screen: modelData

            // While flying, monitors close to the UFO are mapped early.
            readonly property real margin: 500
            readonly property bool is_near:
                   root.pos_x > modelData.x - margin && root.pos_x < modelData.x + modelData.width + margin
                && root.pos_y > modelData.y - margin && root.pos_y < modelData.y + modelData.height + margin

            // After landing only the target monitor keeps its window.
            visible: root.is_placed && (modelData.name === root.name_monitor_target || (root.is_flying && is_near))

            // Above the wallpaper, below all windows, without reserving space.
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "ufo"
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"

            // An empty input region lets every click pass through.
            mask: Region {}

            Ufo {
                width: root.width_ufo
                height: root.height_ufo

                // Translate the global position into this monitor.
                x: root.pos_x - window.modelData.x - width / 2
                y: root.pos_y - window.modelData.y - height / 2 + root.bob
                scale: root.scale_now
                rotation: root.tilt
                is_awake: root.is_awake
                index_light: Math.floor(root.time_total * 5) % 5
            }
        }
    }
}
