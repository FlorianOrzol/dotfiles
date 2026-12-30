// ==============================================================================
// @meta_name        : desktop/overview/WindowTile.qml
// @meta_author      : Florian Orzol
// @meta_version     : 1.0.0
// @meta_date        : 2026-12-28
//
// @desc_short       : One window in the overview: preview, icon, title, slot.
// @desc_detailed    : Pure appearance; selection and actions are handled by
// @desc_detailed    : WindowOverview.qml.
//
// @notes            : The program icon stays visible until a preview arrives, so
// @notes            : a window that delivers no picture is still recognisable.
// ==============================================================================

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

Rectangle {
    id: tile

    required property var toplevel      // HyprlandToplevel shown here
    required property bool is_selected
    readonly property int height_caption: 34

    signal hovered()
    signal clicked()

    // Program ID and the icon of the matching desktop entry.
    readonly property string name_app: toplevel.wayland ? toplevel.wayland.appId : ""
    readonly property var entry: DesktopEntries.heuristicLookup(name_app)
    readonly property string file_icon: Quickshell.iconPath(entry ? entry.icon : name_app, "application-x-executable")

    // Workspace names look like "12 gaming · main 1"; the last part is the slot.
    readonly property string name_slot: toplevel.workspace ? toplevel.workspace.name.split(" · ").pop() : ""

    radius: 12
    color: is_selected ? "#59a98bff" : "#26ffffff"
    border { width: 2; color: is_selected ? "#c9b6ff" : "transparent" }

    // Preview area above the caption.
    Item {
        id: area
        anchors { fill: parent; margins: 8; bottomMargin: tile.height_caption }

        // Placeholder below the preview.
        IconImage {
            anchors.centerIn: parent
            implicitSize: Math.min(72, parent.height * 0.5)
            source: tile.file_icon
            visible: !preview.hasContent
        }

        // Single picture taken when the overview opens, scaled to fit.
        ScreencopyView {
            id: preview
            anchors.centerIn: parent
            captureSource: tile.toplevel.wayland
            constraintSize: Qt.size(area.width, area.height)
            live: false
        }
    }

    // Caption: icon, title and slot.
    Item {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 10; rightMargin: 10 }
        height: tile.height_caption

        IconImage {
            id: icon
            anchors.verticalCenter: parent.verticalCenter
            implicitSize: 18
            source: tile.file_icon
        }
        Text {
            anchors { left: icon.right; right: slot.left; leftMargin: 8; rightMargin: 8; verticalCenter: parent.verticalCenter }
            text: tile.toplevel.title
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: "#ece6ff"
            font.pixelSize: 13
        }
        Text {
            id: slot
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            text: tile.name_slot
            textFormat: Text.PlainText
            color: "#a99bd6"
            font.pixelSize: 12
        }
    }

    // Only real mouse movement selects, not the pointer resting on a tile.
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPositionChanged: tile.hovered()
        onClicked: tile.clicked()
    }
}
