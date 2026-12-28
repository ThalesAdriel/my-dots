pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"

// The notifications of one app: the newest over the edges of the others, or all of them once it is opened.
Item {
    id: root

    // Newest first.
    required property var items
    property bool expanded: false

    signal toggled

    readonly property bool several: root.items.length > 1
    readonly property bool open: root.expanded && root.several

    // 0 with only the newest on show and 1 with all of them.
    property real progress: root.open ? 1 : 0
    readonly property bool moving: root.progress > 0 && root.progress < 1

    Behavior on progress {
        NumberAnimation {
            duration: Theme.durationBase
            easing.type: Easing.Bezier
            easing.bezierCurve: Theme.easingCurve
        }
    }

    readonly property int spacing: 10
    readonly property int edgeHeight: 6
    readonly property int edges: Math.min(root.items.length - 1, 2)

    readonly property real headerSpace: header.height + root.spacing
    readonly property real othersSpace: others.item ? others.item.implicitHeight + root.spacing : 0

    implicitHeight: root.headerSpace * root.progress + front.height + root.edges * root.edgeHeight * (1 - root.progress) + root.othersSpace * root.progress

    function clear(): void {
        for (const notification of root.items.slice())
            notification.dismiss();
    }

    Item {
        id: header

        width: parent.width
        height: 26
        visible: root.progress > 0
        opacity: root.progress

        Text {
            anchors.left: parent.left
            anchors.right: less.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter

            textFormat: Text.PlainText
            text: root.several ? root.items[0].appName || root.items[0].desktopEntry : ""
            color: Theme.textSecondary
            font.family: Theme.sansFamily
            font.pixelSize: Theme.fontSizeSmall
            elide: Text.ElideRight
        }

        PanelButton {
            id: less

            anchors.right: clearButton.left
            anchors.rightMargin: 6
            label: "Show less"
            onActivated: root.toggled()
        }

        PanelButton {
            id: clearButton

            anchors.right: parent.right
            glyph: Glyphs.xmark
            onActivated: root.clear()
        }
    }

    // What shows of the cards behind. Only that, as the cards let the light through.
    Repeater {
        model: root.edges

        delegate: Item {
            id: edge

            required property int index

            readonly property int inset: 10 * (edge.index + 1)

            x: edge.inset
            y: front.y + front.height + root.edgeHeight * edge.index
            width: root.width - edge.inset * 2
            height: root.edgeHeight
            clip: true
            visible: root.progress < 1
            opacity: (1 - root.progress) * (edge.index === 0 ? 0.8 : 0.5)

            Rectangle {
                y: root.edgeHeight - height
                width: parent.width
                height: Theme.cardRadius * 2 + root.edgeHeight
                radius: Theme.cardRadius
                color: Theme.cardBackground
            }
        }
    }

    NotificationCard {
        id: front

        y: root.headerSpace * root.progress
        width: parent.width

        notification: root.items[0] || null
        more: root.open ? 0 : root.items.length - 1
        stacked: root.several && !root.open

        onOpened: root.toggled()
        onCloseRequested: root.open ? root.items[0].dismiss() : root.clear()
    }

    // Built when they are asked for: there may be a hundred.
    Item {
        y: front.y + front.height
        width: parent.width
        height: root.othersSpace * root.progress
        clip: true

        Loader {
            id: others

            y: root.spacing
            width: parent.width
            active: root.progress > 0
            opacity: root.progress

            sourceComponent: Column {
                spacing: root.spacing

                Repeater {
                    model: ScriptModel {
                        values: root.items.slice(1)
                    }

                    delegate: NotificationCard {
                        id: other

                        required property var modelData

                        notification: other.modelData
                        width: root.width
                        onCloseRequested: other.modelData.dismiss()
                    }
                }
            }
        }
    }
}
