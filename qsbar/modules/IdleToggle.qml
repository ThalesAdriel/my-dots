import QtQuick
import Quickshell
import "root:/config"
import "root:/components"

BarButton {
    id: root

    readonly property bool inhibiting: Settings.keepAwake

    // The handle of the mug is lighter than the rest of it, so in the exact middle it looks too far from the next icon.
    leftPadding: root.horizontalPadding + 1
    rightPadding: root.horizontalPadding - 1

    onPrimaryClicked: Settings.keepAwake = !Settings.keepAwake

    overlayContent: Loader {
        id: inhibitorLoader
        source: "root:/modules/WaylandIdleInhibitor.qml"
    }

    Binding {
        target: inhibitorLoader.item
        property: "window"
        value: root.QsWindow.window
        when: inhibitorLoader.status === Loader.Ready
    }

    Binding {
        target: inhibitorLoader.item
        property: "enabled"
        value: root.inhibiting && root.QsWindow.window !== null
        when: inhibitorLoader.status === Loader.Ready
    }

    IconStack {
        glyph: Glyphs.idleBlocked

        IconText {
            anchors.centerIn: parent
            text: Glyphs.idleBlocked
            opacity: root.inhibiting ? 1 : 0
            scale: root.inhibiting ? 1 : 0.7

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.durationBase
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.easingCurve
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.durationBase
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.easingCurve
                }
            }
        }

        IconText {
            anchors.centerIn: parent
            text: Glyphs.idleAllowed
            opacity: root.inhibiting ? 0 : 1
            scale: root.inhibiting ? 0.7 : 1

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.durationBase
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.easingCurve
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.durationBase
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.easingCurve
                }
            }
        }
    }

    BarTooltip {
        anchorItem: root
        shown: root.containsMouse
        text: root.inhibiting ? "Idle inhibited" : "Idle allowed"
    }
}
