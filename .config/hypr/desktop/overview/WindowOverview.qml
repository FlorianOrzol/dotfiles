// ==============================================================================
// @meta_name        : desktop/overview/WindowOverview.qml
// @meta_author      : Florian Orzol
// @meta_version     : 1.0.0
// @meta_date        : 2026-12-28
//
// @desc_short       : Overview of all open windows with previews and filter.
// @desc_detailed    : Opened by SUPER + W on the focused monitor. Windows are
// @desc_detailed    : grouped by virtual desktop; choosing one switches to its
// @desc_detailed    : desktop through VD.focus_window.
//
// @req_modules      : WindowTile.qml, ~/.config/hypr/vd (Hyprland side)
// @notes            : Everything lives in a Loader, so a closed overview holds
// @notes            : neither windows nor previews in memory.
// @notes            : The workspace arithmetic mirrors vd/config.lua.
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

    readonly property int height_tile_max: 320      // tiles shrink from here until all fit
    readonly property int height_tile_min: 130      // below this the list scrolls instead
    readonly property real ratio_tile: 1.45         // width / height of a tile

    // ==========================================================================
    // --- Module Internals ---
    // ==========================================================================

    readonly property int id_vd_hidden: 99          // never listed
    readonly property int id_shared_min: 91
    readonly property int id_shared_max: 94

    property bool is_open: false
    property var screen_target: null
    property string address_chosen: ""

    // Bound to SUPER + W in conf/binds.lua as "quickshell:overview".
    GlobalShortcut {
        name: "overview"
        description: "Toggle the window overview"
        onPressed: root.is_open ? root.is_open = false : root.open()
    }

    // --- open ---
    // @desc_short       : Opens the overview on the focused monitor.
    // @usage            : open()
    // ==========================================================================
    function open() {
        // The screen is fixed while open, even if the focus moves.
        const monitor = Hyprland.focusedMonitor
        screen_target = Quickshell.screens.find(s => monitor && s.name === monitor.name) ?? Quickshell.screens[0]
        is_open = true
    }

    // --- choose ---
    // @desc_short       : Closes the overview and jumps to a window.
    // @usage            : choose(toplevel)
    // @parameter        : toplevel | HyprlandToplevel | Window to focus.
    // ==========================================================================
    function choose(toplevel) {
        // An empty filter result offers nothing to choose.
        if (!toplevel) return

        address_chosen = toplevel.address
        is_open = false
        timer_focus.restart()
    }

    // Wait until the overview has released the keyboard; otherwise Hyprland
    // would hand the focus back to the previous window afterwards.
    Timer {
        id: timer_focus
        interval: 60
        onTriggered: Quickshell.execDetached(["hyprctl", "eval", `VD.focus_window("0x${root.address_chosen}")`])
    }

    // --- group_of ---
    // @desc_short       : Determines the group a workspace is listed under.
    // @usage            : group_of(workspace)
    // @parameter        : workspace | HyprlandWorkspace | Workspace of a window.
    // @returns          : object|null | { order, title }, null = do not list.
    // ==========================================================================
    function group_of(workspace) {
        // Windows without a workspace are just being opened or closed.
        if (!workspace) return null

        // Special workspaces carry negative IDs.
        if (workspace.id < 0) return { order: 1001, title: "Ablage" }

        // Shared slots belong to no desktop.
        if (workspace.id >= id_shared_min && workspace.id <= id_shared_max) return { order: 1000, title: "Geteilt" }

        // The first two digits are the desktop, its name part is the label.
        const id_vd = Math.floor(workspace.id / 100)
        if (id_vd === id_vd_hidden) return null
        return { order: id_vd, title: "Desktop " + workspace.name.split(" · ")[0] }
    }

    // --- build_groups ---
    // @desc_short       : Collects all windows matching the filter by desktop.
    // @usage            : build_groups("chrome")
    // @parameter        : text_filter | string | Words that all have to match.
    // @returns          : array | [{ order, title, windows, index_first }]
    // ==========================================================================
    function build_groups(text_filter) {
        const words = text_filter.toLowerCase().split(/\s+/).filter(w => w)
        const by_order = {}

        for (const toplevel of Hyprland.toplevels.values) {
            const group = group_of(toplevel.workspace)
            if (!group) continue

            // Every word has to appear in program name, title or group title.
            const text = `${toplevel.wayland?.appId ?? ""} ${toplevel.title} ${group.title}`.toLowerCase()
            if (!words.every(w => text.includes(w))) continue

            // Open the group with its first window.
            if (!by_order[group.order]) by_order[group.order] = { order: group.order, title: group.title, windows: [] }
            by_order[group.order].windows.push(toplevel)
        }

        // Sort groups by desktop and windows by workspace, then number them.
        const groups = Object.values(by_order).sort((a, b) => a.order - b.order)
        let index_first = 0
        for (const group of groups) {
            group.windows.sort((a, b) => a.workspace.id - b.workspace.id || a.address.localeCompare(b.address))
            group.index_first = index_first
            index_first += group.windows.length
        }
        return groups
    }

    // ==========================================================================
    // --- Window ---
    // ==========================================================================

    LazyLoader {
        active: root.is_open

        PanelWindow {
            id: window
            screen: root.screen_target

            property var groups: root.build_groups(field.text)
            readonly property var windows: groups.reduce((all, g) => all.concat(g.windows), [])
            property int index_selected: 0

            readonly property int gap: 14
            readonly property int height_title: 34
            readonly property int height_tile: fit_height()
            readonly property int width_tile: Math.round(height_tile * root.ratio_tile)
            readonly property int count_columns: columns_for(width_tile)

            // Above everything, with the keyboard, without reserving space.
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "overview"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            color: "#d90c0a16"

            // Start on the focused workspace, on the first hit while filtering.
            onGroupsChanged: {
                const workspace = Hyprland.focusedMonitor?.activeWorkspace
                const active = windows.findIndex(w => w === Hyprland.activeToplevel && w.workspace === workspace)
                const first = windows.findIndex(w => w.workspace === workspace)
                index_selected = field.text ? 0 : Math.max(0, active >= 0 ? active : first)
            }

            // How many tiles of a given width fit next to each other.
            function columns_for(width) {
                return Math.max(1, Math.floor((list.width + gap) / (width + gap)))
            }

            // Largest tile height at which all groups fit on the screen.
            function fit_height() {
                for (let height = root.height_tile_max; height > root.height_tile_min; height -= 10) {
                    const columns = columns_for(Math.round(height * root.ratio_tile))
                    const rows = groups.reduce((sum, g) => sum + Math.ceil(g.windows.length / columns), 0)
                    if (rows * (height + gap) + groups.length * (height_title + gap) <= list.height) return height
                }
                return root.height_tile_min
            }

            // --- move_row ---
            // @desc_short       : Moves the selection one row up or down.
            // @usage            : move_row(1) / move_row(-1)
            // @parameter        : step | integer | 1 for down, -1 for up.
            // ==================================================================
            function move_row(step) {
                // List all rows as [first index, length] across the groups.
                const rows = []
                for (const group of groups)
                    for (let i = 0; i < group.windows.length; i += count_columns)
                        rows.push([group.index_first + i, Math.min(count_columns, group.windows.length - i)])

                // Keep the column, or use the last tile of a shorter row.
                const row = rows.findIndex(r => index_selected < r[0] + r[1])
                const target = rows[row + step]
                if (target) index_selected = target[0] + Math.min(index_selected - rows[row][0], target[1] - 1)
            }

            // --- move_tile ---
            // @desc_short       : Moves the selection by one tile, wrapping around.
            // @usage            : move_tile(1) / move_tile(-1)
            // @parameter        : step | integer | 1 for next, -1 for previous.
            // ==================================================================
            function move_tile(step) {
                if (windows.length) index_selected = (index_selected + step + windows.length) % windows.length
            }

            // A click next to the tiles closes the overview.
            MouseArea { anchors.fill: parent; onClicked: root.is_open = false }

            // Filter field; it always owns the keyboard and forwards navigation.
            Rectangle {
                id: box_filter
                anchors { top: parent.top; topMargin: 28; horizontalCenter: parent.horizontalCenter }
                width: 460; height: 44; radius: 22
                color: "#33ffffff"
                border { width: 1.5; color: "#80a98bff" }

                TextInput {
                    id: field
                    anchors { fill: parent; leftMargin: 22; rightMargin: 22 }
                    verticalAlignment: TextInput.AlignVCenter
                    focus: true
                    clip: true
                    color: "#ece6ff"
                    font.pixelSize: 17

                    Keys.onPressed: event => {
                        // Every navigation key is consumed, the rest is text.
                        event.accepted = true
                        switch (event.key) {
                        case Qt.Key_Escape: root.is_open = false; break
                        case Qt.Key_Return:
                        case Qt.Key_Enter: root.choose(window.windows[window.index_selected]); break
                        case Qt.Key_Right:
                        case Qt.Key_Tab: window.move_tile(1); break
                        case Qt.Key_Left:
                        case Qt.Key_Backtab: window.move_tile(-1); break
                        case Qt.Key_Down: window.move_row(1); break
                        case Qt.Key_Up: window.move_row(-1); break
                        default: event.accepted = false
                        }
                    }

                    // Hint while nothing has been typed.
                    Text {
                        anchors { fill: parent }
                        verticalAlignment: Text.AlignVCenter
                        visible: !field.text
                        text: window.windows.length + " Fenster – tippen zum Filtern"
                        color: "#8f83b8"
                        font: field.font
                    }
                }
            }

            // Groups below each other; scrolls only if the minimum size is too big.
            Flickable {
                id: list
                anchors {
                    top: box_filter.bottom; bottom: parent.bottom; left: parent.left; right: parent.right
                    topMargin: 18; bottomMargin: 24; leftMargin: 50; rightMargin: 50
                }
                contentHeight: column.height
                interactive: contentHeight > height
                clip: true

                // --- reveal ---
                // @desc_short       : Scrolls until an item is fully visible.
                // @usage            : reveal(item)
                // @parameter        : item | Item | Tile that was selected.
                // ==============================================================
                function reveal(item) {
                    const y_item = item.mapToItem(column, 0, 0).y
                    if (y_item < contentY) contentY = Math.max(0, y_item - window.height_title)
                    else if (y_item + item.height > contentY + height) contentY = y_item + item.height - height
                }

                Column {
                    id: column
                    width: list.width
                    spacing: window.gap

                    Repeater {
                        model: window.groups

                        Column {
                            id: group
                            required property var modelData
                            width: column.width

                            Text {
                                height: window.height_title
                                verticalAlignment: Text.AlignVCenter
                                text: group.modelData.title
                                textFormat: Text.PlainText
                                color: "#c9b6ff"
                                font { pixelSize: 17; bold: true }
                            }

                            Flow {
                                width: parent.width
                                spacing: window.gap

                                Repeater {
                                    model: group.modelData.windows

                                    WindowTile {
                                        id: tile
                                        required property var modelData
                                        required property int index
                                        readonly property int index_total: group.modelData.index_first + index

                                        toplevel: modelData
                                        width: window.width_tile
                                        height: window.height_tile
                                        is_selected: index_total === window.index_selected
                                        onIs_selectedChanged: if (is_selected) list.reveal(tile)
                                        onHovered: window.index_selected = index_total
                                        onClicked: root.choose(modelData)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
