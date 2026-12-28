// ==============================================================================
// @meta_name        : desktop/ufo/Ufo.qml
// @meta_author      : Florian Orzol
// @meta_version     : 1.0.0
// @meta_date        : 2026-12-28
//
// @desc_short       : The drawing of the UFO with its little pilot.
// @desc_detailed    : Pure appearance; position and state come from UfoFlight.qml.
//
// @notes            : The eyes lie within the upper 20 px, because that is all
// @notes            : gaps_out leaves visible above a tiled window.
// ==============================================================================

import QtQuick
import QtQuick.Shapes

Item {
    id: ufo

    // Closed eyes and dimmed lights while asleep.
    property bool is_awake: true

    // Index of the light that is currently lit.
    property int index_light: 0

    // --- Disc ---
    // @desc_short       : Filled ellipse with a vertical gradient.
    // ==========================================================================
    component Disc: Shape {
        id: disc
        property color color_top
        property color color_bottom
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: -1
            fillGradient: LinearGradient {
                x1: 0; y1: 0; x2: 0; y2: disc.height
                GradientStop { position: 0; color: disc.color_top }
                GradientStop { position: 1; color: disc.color_bottom }
            }
            PathAngleArc {
                centerX: disc.width / 2; centerY: disc.height / 2
                radiusX: disc.width / 2; radiusY: disc.height / 2
                startAngle: 0; sweepAngle: 360
            }
        }
    }

    // Engine below the hull.
    Disc { x: 40; y: 58; width: 52; height: 20; color_top: "#6a5a94"; color_bottom: "#a8f0ff" }

    // Pilot.
    Rectangle {
        x: 49; y: 4; width: 34; height: 42; radius: 17
        gradient: Gradient {
            GradientStop { position: 0; color: "#b6f58e" }
            GradientStop { position: 1; color: "#6cc75a" }
        }

        // Two big eyes; flat lines while asleep.
        Repeater {
            model: 2
            Rectangle {
                required property int index
                x: 6 + index * 13
                y: ufo.is_awake ? 6 : 11
                width: 9
                height: ufo.is_awake ? 11 : 2
                radius: width / 2
                color: "#1c1830"

                // Sparkle in the open eye.
                Rectangle { x: 2; y: 2; width: 3.5; height: 3.5; radius: 2; color: "white"; visible: ufo.is_awake }
            }
        }

        // Smile.
        Shape {
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: "#2d5a2a"; strokeWidth: 1.6; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: 17; centerY: 20; radiusX: 5; radiusY: 4; startAngle: 25; sweepAngle: 130 }
            }
        }
    }

    // Glass dome in front of the pilot.
    Rectangle {
        x: 36; y: 0; width: 60; height: 60; radius: 30
        border { width: 1.5; color: "#b0d8f4ff" }
        gradient: Gradient {
            GradientStop { position: 0; color: "#50c8f0ff" }
            GradientStop { position: 1; color: "#2080b0ff" }
        }
    }

    // Hull: dark rim with a bright upper side.
    Disc { x: 0; y: 34; width: 132; height: 38; color_top: "#8f83b8"; color_bottom: "#4b3f72" }
    Disc { x: 4; y: 34; width: 124; height: 28; color_top: "#f1ecff"; color_bottom: "#a99bd6" }

    // Running lights along the rim, following its curve.
    Repeater {
        model: 5
        Rectangle {
            required property int index
            readonly property bool is_lit: ufo.is_awake && ufo.index_light === index
            readonly property var colors: ["#ffb35c", "#ff7ab8", "#c48bff", "#7ad8ff", "#8dff9e"]
            width: 8; height: 8; radius: 4
            x: 66 + (index - 2) * 23 - 4
            y: 62 - Math.pow(index - 2, 2) * 2.6 - 4
            color: is_lit ? Qt.lighter(colors[index], 1.25) : Qt.darker(colors[index], 1.5)

            // Soft halo around the lit lamp.
            Rectangle {
                anchors.centerIn: parent
                width: 18; height: 18; radius: 9; z: -1
                color: parent.colors[parent.index]; opacity: 0.35
                visible: parent.is_lit
            }
        }
    }
}
