pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "root:/config"
import "root:/components"
import "root:/services"

Scope {
    id: scope

    property string openedOn: ""
    property bool rendered: false
    property bool expanded: false
    property bool openedByHover: false

    readonly property bool isLeft: ShelfService.position === "left"
    readonly property bool sharesEdgeWithPlank: PlankService.enabled && PlankService.position === ShelfService.position
    readonly property bool shouldBeOpen: ShelfService.enabled && ShelfService.open

    function syncScreen(): void {
        if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name)
            scope.openedOn = Hyprland.focusedMonitor.name;
    }

    function openShelf(): void {
        scope.syncScreen();
        ShelfService.openShelf();
    }

    function closeShelf(): void {
        scope.openedByHover = false;
        ShelfService.closeShelf();
    }

    function toggleShelf(): void {
        if (ShelfService.open) {
            scope.closeShelf();
        } else {
            scope.openedByHover = false;
            scope.openShelf();
        }
    }

    function targetScreen(): var {
        for (const candidate of Quickshell.screens) {
            if (candidate.name === scope.openedOn)
                return candidate;
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    function glyphForKind(kind: string): string {
        if (kind === "image")
            return Glyphs.image;
        if (kind === "file")
            return Glyphs.folder;
        if (kind === "url")
            return Glyphs.windowMaximize;
        return Glyphs.comment;
    }

    function labelForKind(kind: string): string {
        if (kind === "image")
            return "Image";
        if (kind === "file")
            return "File";
        if (kind === "url")
            return "Link";
        return "Text";
    }

    onShouldBeOpenChanged: {
        if (scope.shouldBeOpen) {
            closeTimer.stop();
            scope.syncScreen();
            scope.rendered = true;
            openTimer.restart();
        } else {
            openTimer.stop();
            scope.openedByHover = false;
            scope.expanded = false;
            if (scope.rendered)
                closeTimer.restart();
        }
    }

    Timer {
        id: openTimer

        interval: 16
        onTriggered: {
            if (scope.shouldBeOpen)
                scope.expanded = true;
        }
    }

    Timer {
        id: closeTimer

        interval: Theme.durationBase + 20
        onTriggered: {
            if (!scope.shouldBeOpen) {
                scope.rendered = false;
                Qt.callLater(gc);
            }
        }
    }

    IpcHandler {
        target: "shelf"

        function toggle(): void {
            scope.toggleShelf();
        }

        function open(): void {
            scope.openedByHover = false;
            scope.openShelf();
        }

        function close(): void {
            scope.closeShelf();
        }

        function parkClipboard(): void {
            scope.openedByHover = false;
            scope.openShelf();
            ShelfService.parkClipboard();
        }

        function clear(): void {
            ShelfService.clearAll();
        }
    }

    // Thin invisible edge drag-sensor: NO MouseArea so normal clicks/scrolls pass through untouched,
    // ONLY a DropArea that auto-opens the Shelf when an external file/image/link drag hits the edge.
    Loader {
        active: ShelfService.enabled && ShelfService.autoOpenOnDrag && !scope.rendered

        sourceComponent: Component {
            PanelWindow {
                id: edgeDragSensor

                screen: scope.targetScreen()

                anchors {
                    left: scope.isLeft
                    right: !scope.isLeft
                    top: true
                    bottom: true
                }

                margins {
                    top: Theme.barHeight + 24
                    bottom: 24
                }

                WlrLayershell.namespace: "qsbar"
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

                implicitWidth: 10
                exclusiveZone: 0
                color: "transparent"
                visible: true

                DropArea {
                    anchors.fill: parent

                    onEntered: drag => {
                        if (drag.hasUrls || drag.hasText || drag.hasHtml) {
                            drag.acceptProposedAction();
                            scope.openedByHover = false;
                            scope.openShelf();
                        }
                    }

                    onDropped: drop => {
                        if (ShelfService.addDrop(drop)) {
                            drop.acceptProposedAction();
                            scope.openedByHover = false;
                            scope.openShelf();
                        }
                    }
                }
            }
        }
    }

    // Thin 3px edge hover sensor (only active when showOnHover is enabled and Shelf has items).
    // If Plank shares the same vertical screen edge, restricted to the top 35% so it never conflicts with Plank.
    Loader {
        active: ShelfService.enabled && ShelfService.showOnHover && ShelfService.items.length > 0 && !scope.rendered

        sourceComponent: Component {
            PanelWindow {
                id: edgeHoverSensor

                screen: scope.targetScreen()

                anchors {
                    left: scope.isLeft
                    right: !scope.isLeft
                    top: true
                    bottom: !scope.sharesEdgeWithPlank
                }

                margins {
                    top: Theme.barHeight + 24
                    bottom: scope.sharesEdgeWithPlank ? 0 : 24
                }

                WlrLayershell.namespace: "qsbar"
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

                implicitWidth: 3
                implicitHeight: scope.sharesEdgeWithPlank ? Math.max(120, Math.round(((edgeHoverSensor.screen ? edgeHoverSensor.screen.height : 1080) - Theme.barHeight - 24) * 0.35)) : 1
                exclusiveZone: 0
                color: "transparent"
                visible: true

                Timer {
                    id: hoverOpenTimer

                    interval: 140
                    onTriggered: {
                        if (edgeHover.hovered && ShelfService.enabled && ShelfService.showOnHover && ShelfService.items.length > 0 && !ShelfService.open) {
                            scope.openedByHover = true;
                            scope.openShelf();
                        }
                    }
                }

                HoverHandler {
                    id: edgeHover

                    onHoveredChanged: {
                        if (hovered)
                            hoverOpenTimer.restart();
                        else
                            hoverOpenTimer.stop();
                    }
                }
            }
        }
    }

    // Floating Shelf panel anchored to the configured screen edge (entire PanelWindow unloaded when closed).
    Loader {
        active: scope.rendered

        sourceComponent: Component {
            PanelWindow {
                id: shelfWindow

                screen: scope.targetScreen()

                anchors {
                    left: scope.isLeft
                    right: !scope.isLeft
                }

                margins {
                    left: scope.isLeft ? 12 : 0
                    right: !scope.isLeft ? 12 : 0
                }

                WlrLayershell.namespace: Theme.panelLayerNamespace
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

                implicitWidth: ShelfService.panelWidth
                implicitHeight: Math.min(480, (shelfWindow.screen ? shelfWindow.screen.height : 1080) - 120)
                exclusiveZone: 0
                color: "transparent"
                visible: true

                Rectangle {
                    id: panel

                    anchors.fill: parent
                    radius: Theme.cardRadius
                    color: Theme.popupBackground
                    border.width: dropArea.containsDrag ? 2 : 1
                    border.color: dropArea.containsDrag ? Theme.accent : Theme.cardBorder
                    clip: true

                    opacity: scope.expanded ? 1.0 : 0.0
                    scale: scope.expanded ? 1.0 : 0.96
                    transform: Translate {
                        x: scope.expanded ? 0 : (scope.isLeft ? -28 : 28)

                        Behavior on x {
                            NumberAnimation {
                                duration: Theme.durationBase
                                easing.type: Easing.Bezier
                                easing.bezierCurve: Theme.easingCurve
                            }
                        }
                    }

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

                    Behavior on border.color {
                        ColorAnimation {
                            duration: Theme.durationFast
                        }
                    }

                    Timer {
                        id: hoverCloseTimer

                        interval: 320
                        onTriggered: {
                            if (scope.openedByHover && !panelHover.hovered && !dropArea.containsDrag)
                                scope.closeShelf();
                        }
                    }

                    HoverHandler {
                        id: panelHover

                        onHoveredChanged: {
                            if (hovered)
                                hoverCloseTimer.stop();
                            else if (scope.openedByHover && !dropArea.containsDrag)
                                hoverCloseTimer.restart();
                        }
                    }

                    DropArea {
                        id: dropArea

                        anchors.fill: parent

                        onEntered: drag => {
                            if (drag.hasUrls || drag.hasText || drag.hasHtml)
                                drag.acceptProposedAction();
                        }

                        onDropped: drop => {
                            if (ShelfService.addDrop(drop))
                                drop.acceptProposedAction();
                        }
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 8

                        // Minimalist single-row header
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            IconText {
                                fillBarHeight: false
                                text: Glyphs.folderOpen
                                color: Theme.accent
                                font.pixelSize: 12
                            }

                            Text {
                                text: "Shelf"
                                color: Theme.textPrimary
                                font.family: Theme.sansFamily
                                font.pixelSize: Theme.fontSize
                                font.weight: Theme.fontWeightStrong
                            }

                            Rectangle {
                                visible: ShelfService.items.length > 0
                                implicitWidth: countText.implicitWidth + 10
                                implicitHeight: 18
                                radius: Theme.pill(18)
                                color: Theme.fillTrack

                                Text {
                                    id: countText

                                    anchors.centerIn: parent
                                    text: String(ShelfService.items.length)
                                    color: Theme.textSecondary
                                    font.family: Theme.sansFamily
                                    font.pixelSize: 10
                                    font.weight: Theme.fontWeightStrong
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                            }

                            PanelButton {
                                glyph: Glyphs.plus
                                accented: true
                                implicitWidth: 26
                                implicitHeight: 24
                                onActivated: ShelfService.parkClipboard()
                            }

                            PanelButton {
                                visible: ShelfService.items.length > 0
                                label: "Clear"
                                implicitHeight: 24
                                onActivated: ShelfService.clearAll()
                            }

                            PanelButton {
                                glyph: Glyphs.xmark
                                implicitWidth: 26
                                implicitHeight: 24
                                onActivated: scope.closeShelf()
                            }
                        }

                        // Brief status pill
                        Rectangle {
                            visible: ShelfService.statusMessage !== ""
                            Layout.fillWidth: true
                            Layout.preferredHeight: 22
                            radius: Theme.radius
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)

                            Text {
                                anchors.centerIn: parent
                                text: ShelfService.statusMessage
                                color: Theme.textPrimary
                                font.family: Theme.sansFamily
                                font.pixelSize: Theme.fontSizeSmall
                            }
                        }

                        // Parked items list or minimal empty drop zone
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            ListView {
                                id: itemsList

                                anchors.fill: parent
                                clip: true
                                spacing: 6
                                model: ShelfService.items
                                visible: ShelfService.items.length > 0

                                delegate: Rectangle {
                                    id: itemCard

                                    required property var modelData
                                    required property int index

                                    width: itemsList.width
                                    implicitHeight: cardRow.implicitHeight + 12
                                    height: implicitHeight
                                    radius: Theme.radius
                                    color: Theme.cardBackground
                                    border.width: 1
                                    border.color: dragMouse.containsMouse ? Theme.accent : Theme.cardBorder

                                    Behavior on border.color {
                                        ColorAnimation {
                                            duration: Theme.durationFast
                                        }
                                    }

                                    // Drag-out helper item
                                    Item {
                                        id: dragProxy

                                        width: 1
                                        height: 1
                                        Drag.dragType: Drag.Automatic
                                        Drag.supportedActions: Qt.CopyAction
                                        Drag.active: dragMouse.drag.active
                                        Drag.mimeData: {
                                            const entry = itemCard.modelData;
                                            if (!entry)
                                                return ({});
                                            if (entry.kind === "file" || entry.kind === "image") {
                                                return {
                                                    "text/uri-list": "file://" + entry.content + "\r\n",
                                                    "text/plain": entry.content
                                                };
                                            }
                                            return {
                                                "text/plain": entry.content
                                            };
                                        }
                                    }

                                    MouseArea {
                                        id: dragMouse

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.OpenHandCursor
                                        drag.target: dragProxy
                                        drag.threshold: 6
                                    }

                                    RowLayout {
                                        id: cardRow

                                        anchors.fill: parent
                                        anchors.margins: 6
                                        spacing: 8

                                        // Compact thumbnail or type icon
                                        Rectangle {
                                            Layout.preferredWidth: 36
                                            Layout.preferredHeight: 36
                                            radius: Theme.radius
                                            color: Theme.fillTrack
                                            clip: true

                                            Image {
                                                anchors.fill: parent
                                                visible: itemCard.modelData.kind === "image"
                                                source: itemCard.modelData.kind === "image" ? itemCard.modelData.preview : ""
                                                fillMode: Image.PreserveAspectCrop
                                                asynchronous: true
                                                cache: false
                                                sourceSize: Qt.size(72, 72)
                                            }

                                            IconText {
                                                anchors.centerIn: parent
                                                fillBarHeight: false
                                                visible: itemCard.modelData.kind !== "image"
                                                text: scope.glyphForKind(itemCard.modelData.kind)
                                                color: Theme.textSecondary
                                                font.pixelSize: 14
                                            }
                                        }

                                        // Compact title & snippet
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1

                                            Text {
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                                text: itemCard.modelData.title || ""
                                                color: Theme.textPrimary
                                                font.family: Theme.sansFamily
                                                font.pixelSize: Theme.fontSizeSmall
                                                font.weight: Theme.fontWeightStrong
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                                text: scope.labelForKind(itemCard.modelData.kind) + " · " + (itemCard.modelData.kind === "image" ? itemCard.modelData.content : (itemCard.modelData.preview || itemCard.modelData.content || ""))
                                                color: Theme.textMuted
                                                font.family: Theme.sansFamily
                                                font.pixelSize: 10
                                            }

                                            RowLayout {
                                                Layout.fillWidth: true
                                                Layout.topMargin: 3
                                                spacing: 4

                                                PanelButton {
                                                    label: "Copy"
                                                    implicitHeight: 20
                                                    onActivated: ShelfService.copyItem(itemCard.modelData.id)
                                                }

                                                PanelButton {
                                                    visible: itemCard.modelData.kind !== "text"
                                                    label: "Open"
                                                    implicitHeight: 20
                                                    onActivated: ShelfService.openItem(itemCard.modelData.id)
                                                }

                                                Item {
                                                    Layout.fillWidth: true
                                                }

                                                PanelButton {
                                                    glyph: Glyphs.xmark
                                                    implicitWidth: 22
                                                    implicitHeight: 20
                                                    onActivated: ShelfService.removeItem(itemCard.modelData.id)
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Minimalist empty drop zone
                            Rectangle {
                                anchors.fill: parent
                                visible: ShelfService.items.length === 0
                                radius: Theme.radius
                                color: Theme.fillTrack
                                border.width: 1
                                border.color: Theme.cardBorder

                                Column {
                                    anchors.centerIn: parent
                                    width: parent.width - 28
                                    spacing: 8

                                    IconText {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        fillBarHeight: false
                                        text: Glyphs.folderOpen
                                        color: Theme.textMuted
                                        font.pixelSize: 20
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        wrapMode: Text.WordWrap
                                        text: "Drop files, images, links, or text"
                                        color: Theme.textSecondary
                                        font.family: Theme.sansFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                    }

                                    PanelButton {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        label: "+ Park clipboard"
                                        onActivated: ShelfService.parkClipboard()
                                    }
                                }
                            }
                        }
                    }

                    // Active drag-over highlight overlay
                    Rectangle {
                        anchors.fill: parent
                        radius: panel.radius
                        visible: dropArea.containsDrag
                        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                        border.width: 2
                        border.color: Theme.accent

                        Column {
                            anchors.centerIn: parent
                            spacing: 6

                            IconText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                fillBarHeight: false
                                text: Glyphs.plus
                                color: Theme.textPrimary
                                font.pixelSize: 20
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "Drop to park"
                                color: Theme.textPrimary
                                font.family: Theme.sansFamily
                                font.pixelSize: Theme.fontSize
                                font.weight: Theme.fontWeightStrong
                            }
                        }
                    }
                }
            }
        }
    }
}
