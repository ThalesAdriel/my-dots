pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/components"
import "root:/services"

// What is dragged up to the bar waits in a panel under it until it is dragged out again. The whole bar takes the drops.
Item {
    id: root

    required property string monitor

    // What the panel hangs from.
    required property Item clock

    readonly property bool shown: ShelfService.enabled && ShelfService.open && ShelfService.monitor === root.monitor
    readonly property bool empty: ShelfService.items.length === 0
    readonly property bool attended: barDrops.containsDrag || barPointer.hovered || ShelfService.carrying || (sheet.item !== null && sheet.item.attended)

    function glyphFor(kind: string): string {
        if (kind === "file")
            return Glyphs.file;
        return kind === "url" ? Glyphs.windowMaximize : Glyphs.comment;
    }

    component Drops: DropArea {
        // Not what is leaving the shelf.
        enabled: !ShelfService.carrying

        onEntered: drag => {
            if (drag.hasUrls || drag.hasText || drag.hasHtml)
                drag.acceptProposedAction();
        }
        onDropped: drop => {
            if (ShelfService.addDrop(drop))
                drop.acceptProposedAction();
        }
    }

    // Only the surface under the pointer hears about a drag, so it opens when the bar is reached and not before.
    Drops {
        id: barDrops

        anchors.fill: parent
        enabled: ShelfService.enabled && ShelfService.autoOpenOnDrag && !ShelfService.carrying
        onContainsDragChanged: {
            if (barDrops.containsDrag)
                ShelfService.peek(root.monitor);
        }
    }

    Item {
        x: root.clock.x
        width: root.clock.width + (button.visible ? button.width : 0)
        height: parent.height

        HoverHandler {
            id: barPointer

            enabled: ShelfService.enabled && ShelfService.showOnHover && !root.empty

            // Once each time the pointer comes, or closing it from the bar would only open it again.
            onHoveredChanged: {
                if (barPointer.hovered)
                    hoverTimer.restart();
                else
                    hoverTimer.stop();
            }
        }

        // Only there while something is waiting.
        BarButton {
            id: button

            anchors.right: parent.right
            visible: ShelfService.enabled && !root.empty
            highlighted: root.shown && !ShelfService.brief

            onPrimaryClicked: {
                if (button.highlighted)
                    ShelfService.closeShelf();
                else
                    ShelfService.openShelf(root.monitor);
            }

            IconStack {
                glyph: Glyphs.inbox

                IconText {
                    anchors.centerIn: parent
                    text: Glyphs.inbox
                }
            }
        }
    }

    Timer {
        id: hoverTimer

        interval: 140
        onTriggered: ShelfService.peek(root.monitor)
    }

    // Long enough to go from the bar to the panel.
    Timer {
        interval: 500
        running: root.shown && ShelfService.brief && !root.attended
        onTriggered: ShelfService.closeShelf()
    }

    BarPopup {
        id: popup

        anchorItem: root.clock
        grabs: false
        shown: root.shown

        Loader {
            id: sheet

            active: popup.live
            sourceComponent: Sheet {
            }
        }
    }

    component Sheet: Item {
        id: panel

        readonly property int padding: 12
        readonly property int tileWidth: 84
        readonly property int tileSpacing: 6
        readonly property bool receiving: panelDrops.containsDrag || barDrops.containsDrag
        readonly property bool attended: panelDrops.containsDrag || panelPointer.hovered

        // Three things wide at least, and seven at most before it scrolls.
        function widthOf(count: int): int {
            return count * (panel.tileWidth + panel.tileSpacing) - panel.tileSpacing;
        }

        implicitWidth: panel.widthOf(Math.max(3, Math.min(ShelfService.items.length, 7))) + panel.padding * 2
        implicitHeight: rows.height + panel.padding * 2

        Behavior on implicitHeight {
            enabled: popup.settled

            NumberAnimation {
                duration: Theme.durationBase
                easing.type: Easing.Bezier
                easing.bezierCurve: Theme.easingCurve
            }
        }

        HoverHandler {
            id: panelPointer
        }

        Drops {
            id: panelDrops

            anchors.fill: parent
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: 6
            radius: Theme.radius
            color: Theme.accent
            opacity: panel.receiving ? 0.35 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.durationFast
                }
            }
        }

        Column {
            id: rows

            x: panel.padding
            y: panel.padding
            width: parent.width - panel.padding * 2
            spacing: 10

            Item {
                width: parent.width
                height: 24

                // Opened by a drag there is only the place to drop it.
                visible: !root.empty || !ShelfService.brief

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: {
                        if (ShelfService.statusMessage !== "")
                            return ShelfService.statusMessage;
                        const count = ShelfService.items.length;
                        return count === 0 ? "Shelf" : count === 1 ? "1 item" : count + " items";
                    }
                    color: Theme.textPrimary
                    font.family: Theme.sansFamily
                    font.pixelSize: Theme.fontSize
                    font.weight: Theme.fontWeightStrong
                }

                Row {
                    anchors.right: parent.right
                    spacing: 4

                    // Adds what was last copied.
                    PanelButton {
                        glyph: Glyphs.plus
                        implicitWidth: 26
                        implicitHeight: 24
                        onActivated: ShelfService.parkClipboard()
                    }

                    PanelButton {
                        glyph: Glyphs.trash
                        visible: !root.empty
                        implicitWidth: 26
                        implicitHeight: 24
                        onActivated: ShelfService.clearAll()
                    }

                    PanelButton {
                        glyph: Glyphs.angleUp
                        implicitWidth: 26
                        implicitHeight: 24
                        onActivated: ShelfService.closeShelf()
                    }
                }
            }

            Item {
                width: parent.width
                height: 78
                visible: root.empty

                Column {
                    anchors.centerIn: parent
                    spacing: 10

                    IconText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        fillBarHeight: false
                        text: Glyphs.inbox
                        color: panel.receiving ? Theme.textPrimary : Theme.textSecondary
                        font.pixelSize: 24
                    }

                    Text {
                        text: panel.receiving ? "Let go to keep it here" : "Drop here, pick it up later"
                        color: panel.receiving ? Theme.textPrimary : Theme.textSecondary
                        font.family: Theme.sansFamily
                        font.pixelSize: Theme.fontSize
                    }
                }
            }

            ListView {
                id: tiles

                width: parent.width
                height: 86
                visible: !root.empty
                orientation: ListView.Horizontal
                spacing: panel.tileSpacing
                clip: true
                model: ShelfService.items

                // Dragging takes a thing out, so only the wheel scrolls.
                interactive: false

                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    orientation: Qt.Vertical
                    onWheel: event => {
                        const most = Math.max(tiles.contentWidth - tiles.width, 0);
                        tiles.contentX = Math.min(Math.max(tiles.contentX - event.angleDelta.y / 120 * panel.tileWidth, 0), most);
                    }
                }

                delegate: Tile {
                    width: panel.tileWidth
                    height: tiles.height
                }
            }
        }
    }

    component Tile: Item {
        id: tile

        required property var modelData

        readonly property bool picture: tile.modelData.kind === "image"

        Item {
            id: proxy

            Drag.dragType: Drag.Automatic
            Drag.supportedActions: Qt.CopyAction
            Drag.active: grip.drag.active
            Drag.mimeData: {
                const content = tile.modelData.content;
                if (tile.modelData.kind === "text" || tile.modelData.kind === "url")
                    return { "text/plain": content };
                return {
                    "text/uri-list": "file://" + content + "\r\n",
                    "text/plain": content
                };
            }
            Drag.onDragStarted: ShelfService.carrying = true
            Drag.onDragFinished: ShelfService.carrying = false
        }

        MouseArea {
            id: grip

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.OpenHandCursor
            drag.target: proxy
            drag.threshold: 6
        }

        Rectangle {
            id: thumb

            anchors.horizontalCenter: parent.horizontalCenter
            width: 64
            height: 64
            radius: Theme.radius
            color: Theme.fillTrack
            clip: true

            Image {
                anchors.fill: parent
                visible: tile.picture
                source: tile.picture ? tile.modelData.preview : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                sourceSize: Qt.size(128, 128)
            }

            IconText {
                anchors.centerIn: parent
                visible: !tile.picture
                fillBarHeight: false
                text: root.glyphFor(tile.modelData.kind)
                color: Theme.textSecondary
                font.pixelSize: 22
            }
        }

        Text {
            anchors.bottom: parent.bottom
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            elide: Text.ElideMiddle
            maximumLineCount: 1
            text: tile.modelData.title || ""
            color: Theme.textSecondary
            font.family: Theme.sansFamily
            font.pixelSize: Theme.fontSizeSmall
        }

        Row {
            anchors.horizontalCenter: thumb.horizontalCenter
            anchors.bottom: thumb.bottom
            anchors.bottomMargin: 4
            visible: tile.hovered
            spacing: 4

            TileButton {
                glyph: Glyphs.copy
                onActivated: ShelfService.copyItem(tile.modelData.id)
            }

            TileButton {
                visible: tile.modelData.kind !== "text"
                glyph: Glyphs.openOutside
                onActivated: ShelfService.openItem(tile.modelData.id)
            }
        }

        TileButton {
            anchors.horizontalCenter: thumb.right
            anchors.top: thumb.top
            anchors.horizontalCenterOffset: -4
            visible: tile.hovered
            glyph: Glyphs.xmark
            onActivated: ShelfService.removeItem(tile.modelData.id)
        }

        readonly property bool hovered: tilePointer.hovered

        HoverHandler {
            id: tilePointer
        }
    }

    // Over a picture, so it brings its own background.
    component TileButton: Rectangle {
        id: tileButton

        required property string glyph

        signal activated

        width: 22
        height: 22
        radius: Theme.pill(height)
        color: tileMouse.containsMouse ? Theme.accent : Theme.solidCard

        IconText {
            anchors.centerIn: parent
            fillBarHeight: false
            text: tileButton.glyph
            font.pixelSize: 10
        }

        MouseArea {
            id: tileMouse

            anchors.fill: parent
            hoverEnabled: true
            onClicked: tileButton.activated()
        }
    }
}
