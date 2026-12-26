pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "root:/config"
import "root:/components"
import "root:/services"

// Floating macOS-style system dock (Plank) with system icon theme, smooth hover magnification,
// drag-to-reorder & file drop pinning, configurable position/appearance, and macOS border decoration.
Scope {
    id: plankRoot

    ContextMenu {
        id: contextMenu
    }

    // Lazy "+ Pin App..." state on Scope so the PanelWindow + EGL swapchain are 0 bytes when closed.
    property bool pinPickerShown: false
    property var pinPickerScreen: null
    property string pinPickerQuery: ""

    readonly property var filteredPinApps: {
        if (!plankRoot.pinPickerShown)
            return [];
        const q = plankRoot.pinPickerQuery.trim().toLowerCase();
        const list = PlankService.unpinnedInstalledApps || [];
        if (q === "")
            return list;
        return list.filter(a => a.name.toLowerCase().indexOf(q) !== -1 || a.id.toLowerCase().indexOf(q) !== -1);
    }

    function openPinPicker(targetScreen: var): void {
        PlankService.catalogLoaded = true;
        plankRoot.pinPickerScreen = targetScreen || null;
        plankRoot.pinPickerQuery = "";
        plankRoot.pinPickerShown = true;
        if (pinPickerWindowLoader.item)
            pinPickerWindowLoader.item.focusSearch();
    }

    function closePinPicker(): void {
        plankRoot.pinPickerShown = false;
        plankRoot.pinPickerQuery = "";
        PlankService.catalogLoaded = false;
        Qt.callLater(gc);
    }

    Loader {
        id: pinPickerWindowLoader
        active: plankRoot.pinPickerShown
        onLoaded: Qt.callLater(() => {
            if (item)
                item.focusSearch();
        })
        sourceComponent: Component {
            PanelWindow {
                id: pinPicker

            function focusSearch(): void {
                searchInput.text = "";
                searchInput.forceActiveFocus();
            }

            screen: plankRoot.pinPickerScreen

            WlrLayershell.namespace: Theme.panelLayerNamespace
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: plankRoot.pinPickerShown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            anchors {
                bottom: true
            }
            margins.bottom: PlankService.iconSize + 36

            exclusiveZone: -1
            color: "transparent"
            implicitWidth: 280
            implicitHeight: 340
            visible: plankRoot.pinPickerShown

            HyprlandFocusGrab {
                windows: [pinPicker]
                active: plankRoot.pinPickerShown && pinPicker.visible
                onCleared: plankRoot.closePinPicker()
            }

            Rectangle {
                anchors.fill: parent
                radius: Math.max(Theme.cardRadius, 14)
                color: Qt.rgba(Theme.popupTint.r, Theme.popupTint.g, Theme.popupTint.b, Math.max(PlankService.dockOpacity, 0.88))
                border.width: PlankService.macBorder ? 1 : 0
                border.color: Qt.rgba(1, 1, 1, 0.18)
                clip: true

                Rectangle {
                    visible: PlankService.macBorder
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 1
                    height: 1
                    color: Qt.rgba(1, 1, 1, 0.12)
                }

                Column {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    Text {
                        text: "Pin Application to Dock"
                        color: Theme.textPrimary
                        font.family: Theme.sansFamily
                        font.pixelSize: Theme.fontSize
                        font.weight: Font.DemiBold
                    }

                    Rectangle {
                        width: parent.width
                        height: 30
                        radius: 8
                        color: Qt.rgba(1, 1, 1, 0.08)
                        border.width: searchInput.activeFocus ? 1 : 0
                        border.color: Theme.accent

                        TextInput {
                            id: searchInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.textPrimary
                            font.family: Theme.sansFamily
                            font.pixelSize: Theme.fontSizeSmall
                            clip: true
                            onTextChanged: plankRoot.pinPickerQuery = text

                            Keys.onEscapePressed: event => {
                                event.accepted = true;
                                plankRoot.closePinPicker();
                            }

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: "Search applications..."
                                color: Theme.textMuted
                                font: parent.font
                                visible: parent.text === ""
                            }
                        }
                    }

                    ListView {
                        width: parent.width
                        height: parent.height - 68
                        clip: true
                        spacing: 2
                        model: plankRoot.filteredPinApps

                        delegate: Rectangle {
                            id: appChoice

                            required property var modelData

                            width: ListView.view.width
                            height: 34
                            radius: 8
                            color: choiceMouse.containsMouse ? Theme.accent : "transparent"

                            Image {
                                id: choiceIcon
                                anchors.left: parent.left
                                anchors.leftMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                width: 20
                                height: 20
                                source: appChoice.modelData.icon
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                cache: false
                                sourceSize.width: 32
                                sourceSize.height: 32
                            }

                            Text {
                                anchors.left: choiceIcon.right
                                anchors.leftMargin: 10
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: appChoice.modelData.name
                                elide: Text.ElideRight
                                color: choiceMouse.containsMouse ? "#ffffff" : Theme.textPrimary
                                font.family: Theme.sansFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.Medium
                            }

                            MouseArea {
                                id: choiceMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    PlankService.pinAppId(appChoice.modelData.id);
                                    plankRoot.closePinPicker();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    }

    Variants {
        model: PlankService.enabled ? Monitors.plank : []

        delegate: PanelWindow {
            id: dockWindow

            required property var modelData
            screen: modelData

            readonly property var hyprMonitor: Hyprland.monitorFor(dockWindow.screen)
            readonly property int monitorId: dockWindow.hyprMonitor ? dockWindow.hyprMonitor.id : -1
            readonly property var dockItems: PlankService.perMonitor ? PlankService.itemsOn(dockWindow.monitorId) : PlankService.dockItems

            readonly property bool plankEnabled: PlankService.enabled
            readonly property bool autoHide: PlankService.autoHide
            readonly property int iconSize: PlankService.iconSize
            readonly property string dockPos: PlankService.position
            readonly property bool isVertical: dockWindow.dockPos === "left" || dockWindow.dockPos === "right"
            readonly property real magnification: PlankService.magnification
            readonly property int dockSpacing: PlankService.dockSpacing
            readonly property bool showTooltips: PlankService.showTooltips
            readonly property bool showRunningDots: PlankService.showRunningDots

            readonly property int padMain: 12
            readonly property int padCross: 8
            readonly property int dotReserve: dockWindow.showRunningDots ? 8 : 0
            readonly property int edgeMargin: 10
            readonly property int liftHeadroom: Math.round((dockWindow.magnification - 1.0) * dockWindow.iconSize) + 28
            readonly property int tooltipHeadroom: dockWindow.showTooltips ? 44 : 16
            readonly property int dockThickness: dockWindow.iconSize + dockWindow.padCross * 2 + dockWindow.dotReserve
            readonly property int maxIconSourcePx: Math.min(96, Math.max(48, Math.round(dockWindow.iconSize * dockWindow.magnification)))

            property bool edgeHovered: false
            property bool revealHeld: false
            property int draggingPinIndex: -1
            property int dragTargetPinIndex: -1
            property bool draggingUnpinned: false
            property int dragInsertPinSlot: -1

            readonly property bool isAnyDragging: dockWindow.draggingPinIndex >= 0 || dockWindow.draggingUnpinned
            readonly property bool menuOpenHere: (contextMenu.shown && contextMenu.screen === dockWindow.screen) || (plankRoot.pinPickerShown && plankRoot.pinPickerScreen === dockWindow.screen)
            readonly property bool dockRevealed: !dockWindow.autoHide || dockHover.hovered || dockWindow.edgeHovered || dockWindow.revealHeld || dockWindow.menuOpenHere || dropArea.containsDrag || dockWindow.isAnyDragging

            // Screen-space offset of this tightly-sized centered layer surface.
            readonly property real screenOffsetX: dockWindow.isVertical ? 0 : (((dockWindow.screen ? dockWindow.screen.width : 1920) - dockWindow.width) / 2)
            readonly property real screenOffsetY: dockWindow.isVertical ? (((dockWindow.screen ? dockWindow.screen.height : 1080) - dockWindow.height) / 2) : 0

            // Continuous pointer position along the dock's main axis (in iconFlow coordinates).
            readonly property real pointerAxis: {
                if (!dockHover.hovered)
                    return -9999;
                if (dockWindow.isVertical)
                    return dockHover.point.position.y - (dockPill.y - dockHitbox.y) - iconFlow.y;
                return dockHover.point.position.x - (dockPill.x - dockHitbox.x) - iconFlow.x;
            }

            function keepRevealedBriefly(): void {
                dockWindow.revealHeld = true;
                hideDelayTimer.restart();
            }

            function openDockBackgroundMenu(localX: real, localY: real): void {
                const menuItems = [
                    {
                        label: "Pin App...",
                        icon: Glyphs.plus,
                        action: () => plankRoot.openPinPicker(dockWindow.screen)
                    }
                ];
                if (dockWindow.dockPos === "bottom")
                    contextMenu.openAbove(dockWindow.screen, dockWindow.screenOffsetX + localX, dockWindow.edgeMargin + dockPill.height + 8, menuItems);
                else
                    contextMenu.openAt(dockWindow.screen, dockWindow.dockPos === "left" ? (dockWindow.edgeMargin + dockPill.width + 8) : ((dockWindow.screen ? dockWindow.screen.width : 1920) - dockWindow.edgeMargin - dockPill.width - 216), dockWindow.screenOffsetY + localY, menuItems);
            }

            WlrLayershell.namespace: Theme.panelLayerNamespace
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            // Anchor ONLY to the active edge so Wayland centers the tight surface automatically (~5x smaller EGL framebuffer).
            anchors {
                bottom: dockWindow.dockPos === "bottom"
                top: false
                left: dockWindow.dockPos === "left"
                right: dockWindow.dockPos === "right"
            }

            exclusiveZone: dockWindow.plankEnabled && PlankService.reservesSpace ? (dockWindow.dockThickness + dockWindow.edgeMargin) : 0
            implicitWidth: dockWindow.isVertical ? (dockWindow.dockThickness + dockWindow.edgeMargin + dockWindow.liftHeadroom + dockWindow.tooltipHeadroom) : Math.max(dockPill.width + 80, 240)
            implicitHeight: dockWindow.isVertical ? Math.max(dockPill.height + 80, 240) : (dockWindow.dockThickness + dockWindow.edgeMargin + dockWindow.liftHeadroom + dockWindow.tooltipHeadroom)
            color: "transparent"

            visible: dockWindow.plankEnabled && dockWindow.dockItems.length > 0

            mask: Region {
                item: dockWindow.dockRevealed ? dockHitbox : edgeTrigger
            }

            Timer {
                id: hideDelayTimer
                interval: 420
                onTriggered: dockWindow.revealHeld = false
            }

            // Intentional dwell before revealing auto-hidden dock so casual clicks near bottom of apps never trigger it.
            Timer {
                id: edgeDwellTimer
                interval: 160
                onTriggered: {
                    dockWindow.edgeHovered = true;
                    dockWindow.keepRevealedBriefly();
                }
            }

            // Razor-thin 3px edge sensor when auto-hide is active.
            Item {
                id: edgeTrigger
                anchors.bottom: dockWindow.dockPos === "bottom" ? parent.bottom : undefined
                anchors.left: dockWindow.dockPos === "left" ? parent.left : undefined
                anchors.right: dockWindow.dockPos === "right" ? parent.right : undefined
                anchors.horizontalCenter: !dockWindow.isVertical ? parent.horizontalCenter : undefined
                anchors.verticalCenter: dockWindow.isVertical ? parent.verticalCenter : undefined
                width: dockWindow.isVertical ? 3 : Math.max(dockPill.width, 240)
                height: dockWindow.isVertical ? Math.max(dockPill.height, 240) : 3

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton

                    onEntered: edgeDwellTimer.restart()
                    onExited: {
                        edgeDwellTimer.stop();
                        dockWindow.edgeHovered = false;
                    }
                }
            }

            // Interactive hitbox tight around dockPill when idle; expands lift headroom only while actively hovering or dragging.
            Item {
                id: dockHitbox

                readonly property int activeHeadroom: (dockHover.hovered || dockWindow.isAnyDragging) ? dockWindow.liftHeadroom : 0
                readonly property int sidePad: (dockHover.hovered || dockWindow.isAnyDragging) ? 8 : 0

                x: {
                    if (dockWindow.dockPos === "left")
                        return dockPill.x;
                    if (dockWindow.dockPos === "right")
                        return dockPill.x - dockHitbox.activeHeadroom;
                    return dockPill.x - dockHitbox.sidePad;
                }
                y: {
                    if (dockWindow.dockPos === "bottom")
                        return dockPill.y - dockHitbox.activeHeadroom;
                    return dockPill.y - dockHitbox.sidePad;
                }
                width: dockWindow.isVertical ? (dockPill.width + dockHitbox.activeHeadroom) : (dockPill.width + dockHitbox.sidePad * 2)
                height: dockWindow.isVertical ? (dockPill.height + dockHitbox.sidePad * 2) : (dockPill.height + dockHitbox.activeHeadroom)

                HoverHandler {
                    id: dockHover
                    onHoveredChanged: {
                        if (hovered) {
                            hideDelayTimer.stop();
                            dockWindow.revealHeld = true;
                        } else if (dockWindow.autoHide) {
                            hideDelayTimer.restart();
                        }
                    }
                }
            }

            // Frosted floating dock pill.
            Rectangle {
                id: dockPill

                width: dockWindow.isVertical ? dockWindow.dockThickness : Math.max(iconFlow.implicitWidth + dockWindow.padMain * 2, dockWindow.iconSize + dockWindow.padMain * 2)
                height: dockWindow.isVertical ? Math.max(iconFlow.implicitHeight + dockWindow.padMain * 2, dockWindow.iconSize + dockWindow.padMain * 2) : dockWindow.dockThickness

                x: {
                    if (dockWindow.dockPos === "left")
                        return dockWindow.dockRevealed ? dockWindow.edgeMargin : -(dockPill.width + 16);
                    if (dockWindow.dockPos === "right")
                        return dockWindow.dockRevealed ? (dockWindow.width - dockWindow.edgeMargin - dockPill.width) : (dockWindow.width + 16);
                    return (dockWindow.width - dockPill.width) / 2;
                }

                y: {
                    if (dockWindow.dockPos === "bottom")
                        return dockWindow.dockRevealed ? (dockWindow.height - dockWindow.edgeMargin - dockPill.height) : (dockWindow.height + 16);
                    return (dockWindow.height - dockPill.height) / 2;
                }

                opacity: dockWindow.dockRevealed ? 1.0 : 0.0
                radius: PlankService.dockRadius
                color: Qt.rgba(Theme.popupTint.r, Theme.popupTint.g, Theme.popupTint.b, PlankService.dockOpacity)
                border.width: dropArea.containsDrag ? 2 : (PlankService.macBorder ? 1 : 0)
                border.color: dropArea.containsDrag ? Theme.accent : Qt.rgba(1, 1, 1, 0.18)

                Behavior on x {
                    enabled: dockWindow.isVertical
                    NumberAnimation {
                        duration: Theme.durationBase
                        easing.type: Easing.Bezier
                        easing.bezierCurve: Theme.easingCurve
                    }
                }

                Behavior on y {
                    enabled: !dockWindow.isVertical
                    NumberAnimation {
                        duration: Theme.durationBase
                        easing.type: Easing.Bezier
                        easing.bezierCurve: Theme.easingCurve
                    }
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.durationFast
                        easing.type: Easing.OutCubic
                    }
                }

                Behavior on width {
                    enabled: !dockWindow.isVertical
                    NumberAnimation {
                        duration: Theme.durationFast
                        easing.type: Easing.Bezier
                        easing.bezierCurve: Theme.easingCurve
                    }
                }

                Behavior on height {
                    enabled: dockWindow.isVertical
                    NumberAnimation {
                        duration: Theme.durationFast
                        easing.type: Easing.Bezier
                        easing.bezierCurve: Theme.easingCurve
                    }
                }

                // Subtle macOS specular top sheen.
                Rectangle {
                    visible: PlankService.macBorder
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.topMargin: 1
                    anchors.leftMargin: Math.min(parent.radius * 0.5, parent.width * 0.25)
                    anchors.rightMargin: Math.min(parent.radius * 0.5, parent.width * 0.25)
                    height: 1
                    color: Qt.rgba(1, 1, 1, 0.14)
                }

                // Right-click on empty dock background opens "+ Pin App..." menu.
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: event => {
                        const mapped = mapToItem(null, event.x, event.y);
                        dockWindow.openDockBackgroundMenu(mapped.x, mapped.y);
                    }
                }

                // Accept dropped .desktop files or app URIs onto the dock to pin them.
                DropArea {
                    id: dropArea
                    anchors.fill: parent
                    keys: ["text/uri-list", "text/plain"]

                    onDropped: drop => {
                        const ok = PlankService.handleDrop(drop.urls, drop.text);
                        drop.accepted = ok;
                    }
                }

                Grid {
                    id: iconFlow

                    anchors.centerIn: parent
                    columns: dockWindow.isVertical ? 1 : Math.max(1, dockWindow.dockItems.length)
                    spacing: dockWindow.dockSpacing

                    Repeater {
                        model: ScriptModel {
                            values: dockWindow.dockItems
                        }

                        delegate: Item {
                            id: dockDelegate

                            required property int index
                            required property var modelData

                            readonly property bool isSeparator: Boolean(dockDelegate.modelData && dockDelegate.modelData.isSeparator)
                            readonly property bool isPinned: Boolean(dockDelegate.modelData && dockDelegate.modelData.pinned)
                            readonly property int pinIndex: dockDelegate.modelData && dockDelegate.modelData.pinIndex !== undefined ? Number(dockDelegate.modelData.pinIndex) : -1
                            readonly property bool isRunning: Boolean(dockDelegate.modelData && dockDelegate.modelData.running)
                            readonly property bool isFocused: Boolean(dockDelegate.modelData && dockDelegate.modelData.focused)
                            readonly property bool isLaunching: Boolean(dockDelegate.modelData && dockDelegate.modelData.launching)
                            readonly property int windowCount: dockDelegate.modelData && dockDelegate.modelData.windowCount ? Number(dockDelegate.modelData.windowCount) : 0

                            // Continuous macOS wave magnification from ancestor HoverHandler.
                            readonly property real delegateCenter: dockWindow.isVertical ? (dockDelegate.y + dockDelegate.height / 2) : (dockDelegate.x + dockDelegate.width / 2)
                            readonly property real axisDistance: (!dockDelegate.isSeparator && dockHover.hovered && !dockWindow.isAnyDragging) ? (Math.abs(dockWindow.pointerAxis - dockDelegate.delegateCenter) / Math.max(1, dockWindow.iconSize + dockWindow.dockSpacing)) : 99
                            readonly property real waveInfluence: {
                                if (dockDelegate.axisDistance >= 1.8)
                                    return 0;
                                const c = Math.cos((dockDelegate.axisDistance / 1.8) * Math.PI * 0.5);
                                return c * c;
                            }
                            readonly property bool isHoveredIcon: !dockDelegate.isSeparator && dockHover.hovered && !dockWindow.isAnyDragging && dockDelegate.axisDistance < 0.52
                            readonly property real targetHoverScale: 1.0 + (dockWindow.magnification - 1.0) * dockDelegate.waveInfluence
                            readonly property real targetHoverLift: Math.round((dockWindow.magnification - 1.0) * 30 * dockDelegate.waveInfluence)

                            // Live visual shift while another icon is being dragged across pinned slots.
                            readonly property real liveShiftOffset: {
                                if (!dockDelegate.isPinned || dockDelegate.isDraggingThis)
                                    return 0;
                                const step = dockWindow.iconSize + dockWindow.dockSpacing;
                                if (dockWindow.draggingPinIndex >= 0 && dockWindow.dragTargetPinIndex >= 0) {
                                    if (dockWindow.dragTargetPinIndex > dockWindow.draggingPinIndex && dockDelegate.pinIndex > dockWindow.draggingPinIndex && dockDelegate.pinIndex <= dockWindow.dragTargetPinIndex)
                                        return -step;
                                    if (dockWindow.dragTargetPinIndex < dockWindow.draggingPinIndex && dockDelegate.pinIndex >= dockWindow.dragTargetPinIndex && dockDelegate.pinIndex < dockWindow.draggingPinIndex)
                                        return step;
                                } else if (dockWindow.draggingUnpinned && dockWindow.dragInsertPinSlot >= 0 && dockDelegate.pinIndex >= dockWindow.dragInsertPinSlot) {
                                    return step;
                                }
                                return 0;
                            }

                            property real clickScale: 1.0
                            property real launchOffset: 0.0
                            property real launchOpacity: 1.0
                            property bool isDraggingThis: false
                            property real dragOffset: 0.0

                            width: dockDelegate.isSeparator ? (dockWindow.isVertical ? dockWindow.iconSize : 10) : (dockWindow.isVertical ? (dockWindow.iconSize + dockWindow.dotReserve) : dockWindow.iconSize)
                            height: dockDelegate.isSeparator ? (dockWindow.isVertical ? 10 : dockWindow.iconSize) : (dockWindow.isVertical ? dockWindow.iconSize : (dockWindow.iconSize + dockWindow.dotReserve))
                            z: dockDelegate.isDraggingThis ? 40 : (dockDelegate.isHoveredIcon ? 25 : 1)

                            // Divider between pinned apps and unpinned running apps.
                            Rectangle {
                                anchors.centerIn: parent
                                visible: dockDelegate.isSeparator
                                width: dockWindow.isVertical ? Math.round(dockWindow.iconSize * 0.68) : 1
                                height: dockWindow.isVertical ? 1 : Math.round(dockWindow.iconSize * 0.68)
                                radius: 1
                                color: Qt.rgba(1, 1, 1, 0.22)
                            }

                            // Crisp click bounce animation.
                            SequentialAnimation {
                                id: clickBounceAnim

                                NumberAnimation {
                                    target: dockDelegate
                                    property: "clickScale"
                                    to: 0.84
                                    duration: 65
                                    easing.type: Easing.OutCubic
                                }
                                NumberAnimation {
                                    target: dockDelegate
                                    property: "clickScale"
                                    to: 1.08
                                    duration: 130
                                    easing.type: Easing.OutBack
                                    easing.overshoot: 1.6
                                }
                                NumberAnimation {
                                    target: dockDelegate
                                    property: "clickScale"
                                    to: 1.0
                                    duration: 110
                                    easing.type: Easing.OutCubic
                                }
                            }

                            // Loading bounce + subtle pulse while app is launching.
                            SequentialAnimation {
                                id: launchBounceAnim
                                running: !dockDelegate.isSeparator && dockDelegate.isLaunching
                                loops: Animation.Infinite

                                onRunningChanged: {
                                    if (!running) {
                                        dockDelegate.launchOffset = 0.0;
                                        dockDelegate.launchOpacity = 1.0;
                                    }
                                }

                                ParallelAnimation {
                                    NumberAnimation {
                                        target: dockDelegate
                                        property: "launchOffset"
                                        from: 0
                                        to: 11
                                        duration: 240
                                        easing.type: Easing.OutQuad
                                    }
                                    NumberAnimation {
                                        target: dockDelegate
                                        property: "launchOpacity"
                                        from: 1.0
                                        to: 0.68
                                        duration: 240
                                        easing.type: Easing.OutQuad
                                    }
                                }

                                ParallelAnimation {
                                    NumberAnimation {
                                        target: dockDelegate
                                        property: "launchOffset"
                                        from: 11
                                        to: 0
                                        duration: 260
                                        easing.type: Easing.InQuad
                                    }
                                    NumberAnimation {
                                        target: dockDelegate
                                        property: "launchOpacity"
                                        from: 0.68
                                        to: 1.0
                                        duration: 260
                                        easing.type: Easing.InQuad
                                    }
                                }

                                PauseAnimation {
                                    duration: 140
                                }
                            }

                            // Floating tooltip pill above/beside the hovered icon.
                            Rectangle {
                                id: tooltipPill

                                visible: dockWindow.showTooltips && !dockDelegate.isSeparator && (opacity > 0.01)
                                opacity: (dockWindow.showTooltips && dockDelegate.isHoveredIcon && !contextMenu.shown && !plankRoot.pinPickerShown) ? 1.0 : 0.0

                                anchors.horizontalCenter: !dockWindow.isVertical ? iconHolder.horizontalCenter : undefined
                                anchors.bottom: dockWindow.dockPos === "bottom" ? iconHolder.top : undefined
                                anchors.bottomMargin: 12

                                anchors.verticalCenter: dockWindow.isVertical ? iconHolder.verticalCenter : undefined
                                anchors.left: dockWindow.dockPos === "left" ? iconHolder.right : undefined
                                anchors.leftMargin: 12
                                anchors.right: dockWindow.dockPos === "right" ? iconHolder.left : undefined
                                anchors.rightMargin: 12

                                width: tooltipText.implicitWidth + 20
                                height: tooltipText.implicitHeight + 10
                                radius: 8
                                color: Qt.rgba(Theme.popupTint.r, Theme.popupTint.g, Theme.popupTint.b, Math.max(PlankService.dockOpacity, 0.88))
                                border.width: PlankService.macBorder ? 1 : 0
                                border.color: Qt.rgba(1, 1, 1, 0.16)
                                z: 30

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.durationFast
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Text {
                                    id: tooltipText
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: {
                                        if (dockDelegate.isSeparator || !dockDelegate.modelData)
                                            return "";
                                        const name = String(dockDelegate.modelData.name || "");
                                        return dockDelegate.windowCount > 1 ? (name + " (" + dockDelegate.windowCount + ")") : name;
                                    }
                                    color: Theme.textPrimary
                                    font.family: Theme.sansFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: Font.DemiBold
                                }
                            }

                            // App icon container with smooth magnification, lift, and drag translation.
                            Item {
                                id: iconHolder

                                visible: !dockDelegate.isSeparator
                                width: dockWindow.iconSize
                                height: dockWindow.iconSize

                                x: {
                                    const lift = dockDelegate.targetHoverLift + dockDelegate.launchOffset;
                                    if (dockWindow.dockPos === "left")
                                        return dockWindow.dotReserve + lift;
                                    if (dockWindow.dockPos === "right")
                                        return -lift;
                                    return dockDelegate.isDraggingThis ? dockDelegate.dragOffset : dockDelegate.liveShiftOffset;
                                }

                                y: {
                                    const lift = dockDelegate.targetHoverLift + dockDelegate.launchOffset;
                                    if (dockWindow.dockPos === "bottom")
                                        return -lift;
                                    return dockDelegate.isDraggingThis ? dockDelegate.dragOffset : dockDelegate.liveShiftOffset;
                                }

                                opacity: dockDelegate.isDraggingThis ? 0.88 : dockDelegate.launchOpacity

                                transformOrigin: {
                                    if (dockWindow.dockPos === "left")
                                        return Item.Left;
                                    if (dockWindow.dockPos === "right")
                                        return Item.Right;
                                    return Item.Bottom;
                                }
                                scale: (dockDelegate.isDraggingThis ? 1.12 : dockDelegate.targetHoverScale) * dockDelegate.clickScale

                                Behavior on scale {
                                    NumberAnimation {
                                        duration: 120
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Behavior on x {
                                    enabled: !dockDelegate.isLaunching && !dockDelegate.isDraggingThis
                                    NumberAnimation {
                                        duration: 120
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Behavior on y {
                                    enabled: !dockDelegate.isLaunching && !dockDelegate.isDraggingThis
                                    NumberAnimation {
                                        duration: 120
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                // Soft rounded highlight behind hovered icon.
                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: -3
                                    radius: Math.round(dockWindow.iconSize * 0.26)
                                    color: dockDelegate.isHoveredIcon ? Qt.rgba(1, 1, 1, 0.11) : "transparent"

                                    Behavior on color {
                                        ColorAnimation {
                                            duration: Theme.durationFast
                                        }
                                    }
                                }

                                Image {
                                    id: appIcon

                                    anchors.fill: parent
                                    source: dockDelegate.isSeparator || !dockDelegate.modelData ? "" : dockDelegate.modelData.icon
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    mipmap: true
                                    asynchronous: true
                                    cache: false
                                    sourceSize.width: dockWindow.maxIconSourcePx
                                    sourceSize.height: dockWindow.maxIconSourcePx
                                    visible: status === Image.Ready
                                }

                                // Fallback rounded tile if an app has no resolved icon.
                                Rectangle {
                                    anchors.fill: parent
                                    radius: Math.round(dockWindow.iconSize * 0.24)
                                    color: Qt.rgba(1, 1, 1, 0.12)
                                    border.width: 1
                                    border.color: Qt.rgba(1, 1, 1, 0.18)
                                    visible: appIcon.status !== Image.Ready

                                    Text {
                                        anchors.centerIn: parent
                                        text: Glyphs.apps
                                        font.family: Theme.iconFamily
                                        font.weight: Font.Black
                                        font.pixelSize: Math.round(dockWindow.iconSize * 0.44)
                                        color: Theme.textPrimary
                                    }
                                }
                            }

                            // Active / running indicator dot cleanly aligned below (or beside) the icon.
                            Rectangle {
                                id: runningDot

                                visible: dockWindow.showRunningDots && !dockDelegate.isSeparator && dockDelegate.isRunning
                                anchors.horizontalCenter: !dockWindow.isVertical ? parent.horizontalCenter : undefined
                                anchors.bottom: dockWindow.dockPos === "bottom" ? parent.bottom : undefined
                                anchors.verticalCenter: dockWindow.isVertical ? parent.verticalCenter : undefined
                                anchors.left: dockWindow.dockPos === "left" ? parent.left : undefined
                                anchors.right: dockWindow.dockPos === "right" ? parent.right : undefined

                                width: dockWindow.isVertical ? 4 : (dockDelegate.isFocused ? 12 : (dockDelegate.windowCount > 1 ? 7 : 4))
                                height: dockWindow.isVertical ? (dockDelegate.isFocused ? 12 : (dockDelegate.windowCount > 1 ? 7 : 4)) : 4
                                radius: 2
                                color: dockDelegate.isFocused ? Theme.accent : Qt.rgba(1, 1, 1, 0.85)

                                Behavior on width {
                                    NumberAnimation {
                                        duration: Theme.durationFast
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Behavior on height {
                                    NumberAnimation {
                                        duration: Theme.durationFast
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Behavior on color {
                                    ColorAnimation {
                                        duration: Theme.durationFast
                                    }
                                }
                            }

                            // Click, right-click context menu, and drag-to-reorder for pinned apps.
                            MouseArea {
                                id: iconMouse

                                property real pressAxis: 0
                                property bool dragged: false

                                anchors.fill: parent
                                enabled: !dockDelegate.isSeparator
                                hoverEnabled: false
                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                cursorShape: dockDelegate.isDraggingThis ? Qt.ClosedHandCursor : Qt.PointingHandCursor

                                onPressed: event => {
                                    iconMouse.dragged = false;
                                    if (event.button === Qt.LeftButton && !dockDelegate.isSeparator)
                                        iconMouse.pressAxis = dockWindow.isVertical ? event.y : event.x;
                                }

                                onPositionChanged: event => {
                                    if (dockDelegate.isSeparator || !(event.buttons & Qt.LeftButton))
                                        return;
                                    const delta = (dockWindow.isVertical ? event.y : event.x) - iconMouse.pressAxis;
                                    if (!iconMouse.dragged && Math.abs(delta) > 8) {
                                        iconMouse.dragged = true;
                                        dockDelegate.isDraggingThis = true;
                                        if (dockDelegate.isPinned) {
                                            dockWindow.draggingPinIndex = dockDelegate.pinIndex;
                                            dockWindow.dragTargetPinIndex = dockDelegate.pinIndex;
                                        } else {
                                            dockWindow.draggingUnpinned = true;
                                        }
                                    }
                                    if (!iconMouse.dragged)
                                        return;

                                    dockDelegate.dragOffset = delta;
                                    const step = Math.max(1, dockWindow.iconSize + dockWindow.dockSpacing);
                                    const pinCount = PlankService.visiblePinnedCount;

                                    if (dockDelegate.isPinned) {
                                        const shift = Math.round(delta / step);
                                        const maxIdx = Math.max(0, pinCount - 1);
                                        dockWindow.dragTargetPinIndex = Math.max(0, Math.min(maxIdx, dockDelegate.pinIndex + shift));
                                    } else {
                                        const draggedCenter = dockDelegate.delegateCenter + delta;
                                        const pinnedBoundary = pinCount * step + dockWindow.dockSpacing;
                                        if (draggedCenter < pinnedBoundary) {
                                            const slot = Math.floor(Math.max(0, draggedCenter) / step);
                                            dockWindow.dragInsertPinSlot = Math.max(0, Math.min(pinCount, slot));
                                        } else {
                                            dockWindow.dragInsertPinSlot = -1;
                                        }
                                    }
                                }

                                onReleased: event => {
                                    if (iconMouse.dragged) {
                                        const fromPin = dockDelegate.pinIndex;
                                        const targetPin = dockWindow.dragTargetPinIndex;
                                        const insertSlot = dockWindow.dragInsertPinSlot;
                                        const wasPinned = dockDelegate.isPinned;
                                        const itemData = dockDelegate.modelData;

                                        dockDelegate.isDraggingThis = false;
                                        dockDelegate.dragOffset = 0;
                                        dockWindow.draggingPinIndex = -1;
                                        dockWindow.dragTargetPinIndex = -1;
                                        dockWindow.draggingUnpinned = false;
                                        dockWindow.dragInsertPinSlot = -1;

                                        if (wasPinned && targetPin >= 0 && targetPin !== fromPin)
                                            PlankService.movePinnedApp(fromPin, targetPin);
                                        else if (!wasPinned && insertSlot >= 0 && itemData && itemData.appId)
                                            PlankService.pinAppAt(itemData.appId, insertSlot);
                                        return;
                                    }
                                    dockDelegate.isDraggingThis = false;
                                    dockDelegate.dragOffset = 0;
                                    dockWindow.draggingPinIndex = -1;
                                    dockWindow.dragTargetPinIndex = -1;
                                    dockWindow.draggingUnpinned = false;
                                    dockWindow.dragInsertPinSlot = -1;
                                }

                                onCanceled: {
                                    dockDelegate.isDraggingThis = false;
                                    dockDelegate.dragOffset = 0;
                                    dockWindow.draggingPinIndex = -1;
                                    dockWindow.dragTargetPinIndex = -1;
                                    dockWindow.draggingUnpinned = false;
                                    dockWindow.dragInsertPinSlot = -1;
                                    iconMouse.dragged = false;
                                }

                                onClicked: event => {
                                    if (iconMouse.dragged) {
                                        iconMouse.dragged = false;
                                        return;
                                    }
                                    const itemData = dockDelegate.modelData;
                                    if (!itemData || itemData.isSeparator)
                                        return;

                                    if (event.button === Qt.LeftButton) {
                                        dockDelegate.isDraggingThis = false;
                                        dockDelegate.dragOffset = 0;
                                        dockWindow.draggingPinIndex = -1;
                                        dockWindow.dragTargetPinIndex = -1;
                                        dockWindow.draggingUnpinned = false;
                                        dockWindow.dragInsertPinSlot = -1;
                                        clickBounceAnim.restart();
                                        PlankService.activateItem(itemData, dockWindow.monitorId);
                                    } else if (event.button === Qt.MiddleButton) {
                                        dockDelegate.isDraggingThis = false;
                                        dockDelegate.dragOffset = 0;
                                        dockWindow.draggingPinIndex = -1;
                                        dockWindow.dragTargetPinIndex = -1;
                                        dockWindow.draggingUnpinned = false;
                                        dockWindow.dragInsertPinSlot = -1;
                                        clickBounceAnim.restart();
                                        PlankService.launchItem(itemData);
                                    } else if (event.button === Qt.RightButton) {
                                        const mapped = dockDelegate.mapToItem(null, dockDelegate.width / 2, dockDelegate.height / 2);
                                        const menuItems = [];

                                        if (itemData.running) {
                                            const targetAddresses = (itemData.windows || []).map(w => String(w.address || "")).filter(a => a !== "");
                                            const targetPids = (itemData.windows || []).map(w => Number(w.pid || 0)).filter(p => p > 1);
                                            const primaryAddress = targetAddresses.length > 0 ? targetAddresses[0] : "";

                                            menuItems.push({
                                                label: itemData.focused && itemData.windowCount > 1 ? "Next Window" : "Focus Window",
                                                icon: Glyphs.windowMaximize,
                                                action: () => PlankService.activateItem(itemData, dockWindow.monitorId)
                                            });
                                            menuItems.push({
                                                label: "New Window",
                                                icon: Glyphs.plus,
                                                action: () => PlankService.launchItem(itemData)
                                            });
                                            menuItems.push({ separator: true });
                                            menuItems.push({
                                                label: itemData.pinned ? "Unpin from Dock" : "Pin to Dock",
                                                icon: Glyphs.apps,
                                                action: () => PlankService.togglePin(itemData)
                                            });
                                            menuItems.push({
                                                label: "Pin App...",
                                                icon: Glyphs.plus,
                                                action: () => plankRoot.openPinPicker(dockWindow.screen)
                                            });
                                            menuItems.push({ separator: true });
                                            if (primaryAddress !== "") {
                                                menuItems.push({
                                                    label: "Close Window",
                                                    icon: Glyphs.xmark,
                                                    destructive: true,
                                                    action: () => PlankService.closeAddresses([primaryAddress])
                                                });
                                            }
                                            menuItems.push({
                                                label: "Quit Application",
                                                icon: Glyphs.power,
                                                destructive: true,
                                                action: () => PlankService.quitApp(targetAddresses, targetPids)
                                            });
                                        } else {
                                            menuItems.push({
                                                label: "Launch",
                                                icon: Glyphs.play,
                                                action: () => PlankService.launchItem(itemData)
                                            });
                                            menuItems.push({ separator: true });
                                            menuItems.push({
                                                label: itemData.pinned ? "Unpin from Dock" : "Pin to Dock",
                                                icon: Glyphs.apps,
                                                action: () => PlankService.togglePin(itemData)
                                            });
                                            menuItems.push({
                                                label: "Pin App...",
                                                icon: Glyphs.plus,
                                                action: () => plankRoot.openPinPicker(dockWindow.screen)
                                            });
                                        }

                                        if (dockWindow.dockPos === "bottom") {
                                            contextMenu.openAbove(dockWindow.screen, dockWindow.screenOffsetX + mapped.x, dockWindow.edgeMargin + dockPill.height + 8, menuItems);
                                        } else {
                                            const mx = dockWindow.dockPos === "left" ? (dockWindow.edgeMargin + dockPill.width + 8) : ((dockWindow.screen ? dockWindow.screen.width : 1920) - dockWindow.edgeMargin - dockPill.width - 216);
                                            contextMenu.openAt(dockWindow.screen, mx, dockWindow.screenOffsetY + mapped.y, menuItems);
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
}
