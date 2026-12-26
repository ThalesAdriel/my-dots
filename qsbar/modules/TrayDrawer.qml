pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import "root:/config"
import "root:/components"
import "root:/services"

Item {
    id: root

    property bool expanded: false

    readonly property bool resolved: TrayLayout.items.length > 0 || settleTimer.expired
    readonly property int itemWidth: Theme.iconSize + Theme.iconPadding + 4
    readonly property int itemSpacing: Theme.iconPadding + 2
    readonly property int step: root.itemWidth + root.itemSpacing

    // The entry being dragged, and where it lands if let go now.
    property var dragEntry: null
    property bool dragOutside: false
    property int dragIndex: 0

    // Measured from the right edge, the one that stays put while the drawer changes width.
    property real dragFromRight: 0
    readonly property real dragX: root.width - root.dragFromRight

    // The dragged icon already counted in the place it would take, so the others make room for it.
    readonly property var sections: root.dragEntry ? TrayLayout.preview(root.dragEntry.key, root.dragOutside, root.dragIndex) : TrayLayout.sections
    readonly property int insideCount: root.resolved ? root.sections.inside.length : 3

    // With nothing outside yet, a drag opens an empty place there to drop on.
    readonly property bool emptyOutside: root.dragEntry !== null && root.sections.outside.length === 0

    // The entry the menu belongs to, or belonged to last.
    property var menuEntry: null

    // A click on the entry whose menu is up has already closed it, by taking the focus grab away.
    function toggleMenu(entry: var): void {
        if (root.menuEntry === entry && (trayMenu.shown || trayMenu.dismissing)) {
            trayMenu.shown = false;
            return;
        }

        root.menuEntry = entry;
        trayMenu.shown = true;
    }

    function aim(): void {
        if (!root.dragEntry)
            return;

        const outside = root.dragX < toggleButton.x + toggleButton.width / 2;
        const others = (outside ? root.sections.outside : root.sections.inside).filter(key => key !== root.dragEntry.key).length;
        const start = outside ? 0 : drawer.x + drawer.padding;

        root.dragOutside = outside;
        root.dragIndex = Math.max(Math.min(Math.floor((root.dragX - start) / root.step), others), 0);

        // An icon brought to a closed drawer opens it.
        if (!outside)
            root.expanded = true;
    }

    function startDrag(entry: var): void {
        const section = entry.outside ? root.sections.outside : root.sections.inside;
        trayMenu.shown = false;
        root.dragOutside = entry.outside;
        root.dragIndex = section.indexOf(entry.key);
        root.dragEntry = entry;
    }

    function endDrag(save: bool): void {
        const entry = root.dragEntry;
        if (!entry)
            return;

        const from = entry.x;
        if (save)
            TrayLayout.move(entry.key, root.dragOutside, root.dragIndex);
        root.dragEntry = null;
        entry.settleFrom(from);
    }

    onDragXChanged: root.aim()

    implicitWidth: drawer.x + drawer.width
    implicitHeight: Theme.barHeight
    clip: true

    Timer {
        id: settleTimer
        property bool expired: false
        interval: 1500
        running: true
        onTriggered: settleTimer.expired = true
    }

    // One menu for the drawer, moved to whichever entry asks for it, rather than a layer surface per tray icon.
    TrayMenu {
        id: trayMenu

        anchorItem: root.menuEntry ? root.menuEntry : toggleButton
        menuHandle: root.menuEntry && !root.menuEntry.isPlaceholder ? root.menuEntry.modelData.menu : null
    }

    // What sits outside, left of the arrow.
    Item {
        id: outsideArea

        width: (root.emptyOutside ? 1 : root.sections.outside.length) * root.step
        height: Theme.barHeight

        Behavior on width {
            NumberAnimation {
                duration: Theme.durationBase
                easing.type: Easing.Bezier
                easing.bezierCurve: Theme.easingCurve
            }
        }
    }

    BarButton {
        id: toggleButton

        anchors.left: outsideArea.right
        highlighted: root.expanded
        onPrimaryClicked: root.expanded = !root.expanded

        IconStack {
            glyph: Glyphs.expand

            IconText {
                anchors.centerIn: parent
                text: root.expanded ? Glyphs.collapse : Glyphs.expand
            }
        }
    }

    Item {
        id: drawer

        readonly property int padding: 5

        anchors.left: toggleButton.right
        height: Theme.barHeight
        width: root.expanded ? Math.max(root.insideCount * root.step - root.itemSpacing, 0) + drawer.padding * 2 : 0

        Behavior on width {
            NumberAnimation {
                duration: root.dragEntry ? Theme.durationBase : Theme.durationDrawer
                easing.type: Easing.Bezier
                easing.bezierCurve: Theme.easingCurve
            }
        }
    }

    // Where the dragged icon lands, or the empty place outside.
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: root.emptyOutside || !root.dragEntry ? 0 : root.dragEntry.slotX
        width: root.itemWidth
        height: Theme.barHeight - 8
        radius: Theme.hoverRadius
        visible: root.dragEntry !== null
        color: root.emptyOutside ? "transparent" : Theme.fillTrack
        border.width: 1
        border.color: Theme.cardBorder
    }

    Repeater {
        // A plain array rebuilds every delegate whenever the tray changes.
        model: ScriptModel {
            values: root.resolved ? TrayLayout.items : [1, 2, 3]
        }

        delegate: Item {
            id: trayEntry

            required property int index
            required property var modelData

            readonly property bool isPlaceholder: !root.resolved
            readonly property string key: trayEntry.isPlaceholder ? "" : TrayLayout.keyOf(trayEntry.modelData)
            readonly property bool outside: !trayEntry.isPlaceholder && root.sections.outside.indexOf(trayEntry.key) !== -1
            readonly property int slot: trayEntry.isPlaceholder ? trayEntry.index : (trayEntry.outside ? root.sections.outside : root.sections.inside).indexOf(trayEntry.key)
            readonly property bool dragged: root.dragEntry === trayEntry
            readonly property bool revealed: root.expanded || trayEntry.outside

            // Only the place in the row slides; the drawer already moves on its own.
            property real place: Math.max(trayEntry.slot, 0) * root.step
            property real settle: 0
            readonly property real slotX: trayEntry.place + (trayEntry.outside ? 0 : drawer.x + drawer.padding)

            // From where it was let go to its place.
            function settleFrom(from: real): void {
                trayEntry.settle = from - trayEntry.slotX;
                settleAnimation.restart();
            }

            readonly property bool menuShown: root.menuEntry === trayEntry && trayMenu.shown

            Component.onDestruction: {
                if (trayEntry.dragged)
                    root.dragEntry = null;
                if (root.menuEntry === trayEntry) {
                    trayMenu.shown = false;
                    root.menuEntry = null;
                }
            }

            x: trayEntry.dragged ? Math.max(Math.min(root.dragX - trayEntry.width / 2, root.width - trayEntry.width), 0) : trayEntry.slotX + trayEntry.settle
            z: trayEntry.dragged ? 1 : 0
            anchors.verticalCenter: parent.verticalCenter
            width: root.itemWidth
            height: Theme.barHeight - 8

            opacity: trayEntry.revealed ? 1 : 0
            scale: trayEntry.revealed ? 1 : 0.6

            Behavior on place {
                NumberAnimation {
                    duration: Theme.durationBase
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.easingCurve
                }
            }

            NumberAnimation {
                id: settleAnimation

                target: trayEntry
                property: "settle"
                to: 0
                duration: Theme.durationBase
                easing.type: Easing.Bezier
                easing.bezierCurve: Theme.easingCurve
            }

            Behavior on opacity {
                SequentialAnimation {
                    PauseAnimation {
                        duration: root.expanded ? trayEntry.slot * 45 : 0
                    }
                    NumberAnimation {
                        duration: Theme.durationBase
                        easing.type: Easing.Bezier
                        easing.bezierCurve: Theme.easingCurve
                    }
                }
            }

            Behavior on scale {
                SequentialAnimation {
                    PauseAnimation {
                        duration: root.expanded ? trayEntry.slot * 45 : 0
                    }
                    NumberAnimation {
                        duration: Theme.durationBase
                        easing.type: Easing.Bezier
                        easing.bezierCurve: Theme.easingCurve
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: Theme.hoverRadius
                visible: !trayEntry.isPlaceholder
                color: {
                    if (trayEntry.menuShown)
                        return Theme.fillHover;
                    return trayMouse.containsPress ? Theme.fillPressed : trayMouse.containsMouse ? Theme.fillHover : "transparent";
                }
            }

            Skeleton {
                anchors.centerIn: parent
                width: Theme.iconSize
                height: Theme.iconSize
                active: trayEntry.isPlaceholder
            }

            IconImage {
                anchors.centerIn: parent
                implicitSize: Theme.iconSize + 4
                visible: !trayEntry.isPlaceholder
                source: trayEntry.isPlaceholder ? "" : trayEntry.modelData.icon
                scale: trayEntry.dragged ? 1.2 : 1

                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.durationFast
                    }
                }
            }

            MouseArea {
                id: trayMouse

                property real pressX: 0
                property bool moved: false

                anchors.fill: parent
                enabled: !trayEntry.isPlaceholder
                hoverEnabled: true
                preventStealing: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                onPressed: event => {
                    trayMouse.moved = false;
                    trayMouse.pressX = event.x;
                }

                onPositionChanged: event => {
                    if (!(trayMouse.pressedButtons & Qt.LeftButton))
                        return;
                    if (!trayMouse.moved && Math.abs(event.x - trayMouse.pressX) < Application.styleHints.startDragDistance)
                        return;

                    const fromRight = root.width - trayMouse.mapToItem(root, event.x, 0).x;
                    if (!trayMouse.moved) {
                        trayMouse.moved = true;
                        root.startDrag(trayEntry);
                    }
                    root.dragFromRight = fromRight;
                }

                onReleased: {
                    if (trayEntry.dragged)
                        root.endDrag(true);
                }

                onCanceled: {
                    if (trayEntry.dragged)
                        root.endDrag(false);
                }

                onClicked: event => {
                    if (trayMouse.moved)
                        return;
                    if (event.button === Qt.LeftButton) {
                        if (trayEntry.modelData.onlyMenu)
                            root.toggleMenu(trayEntry);
                        else
                            trayEntry.modelData.activate();
                    } else if (event.button === Qt.RightButton) {
                        root.toggleMenu(trayEntry);
                    } else {
                        trayEntry.modelData.secondaryActivate();
                    }
                }

                onWheel: event => trayEntry.modelData.scroll(event.angleDelta.x, event.angleDelta.y)
            }

            BarTooltip {
                anchorItem: trayEntry
                shown: trayMouse.containsMouse && !root.dragEntry && !trayEntry.isPlaceholder && !trayEntry.menuShown
                text: {
                    if (trayEntry.isPlaceholder)
                        return "";
                    const candidates = [trayEntry.modelData.tooltipTitle, trayEntry.modelData.title, trayEntry.modelData.id];
                    for (const candidate of candidates) {
                        if (typeof candidate === "string" && candidate.length > 0)
                            return candidate;
                    }
                    return "";
                }
            }
        }
    }
}
