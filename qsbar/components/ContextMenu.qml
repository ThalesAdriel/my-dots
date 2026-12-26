pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "root:/config"

// Clean minimal qsbar floating context menu matching TrayMenu's compact look.
// Root is a Scope; the PanelWindow itself lives inside a lazy Loader so closed menus hold 0 EGL/QQuickWindow RAM.
Scope {
    id: root

    // Array of { label, icon?, iconFamily?, shortcut?, checked?, enabled?, destructive?, separator?, action? }
    property var items: []
    property bool shown: false
    property bool rendered: false
    property bool anchorAbove: false
    property bool centerHorizontally: false
    property real targetX: 0
    property real targetY: 0
    property real bottomOffset: 0
    property int minWidth: 184
    property int maxWidth: 260
    property var screen: null

    signal itemTriggered(var item, int index)
    signal dismissed

    readonly property bool hasAnyLeading: {
        const list = root.items || [];
        for (let i = 0; i < list.length; i++) {
            const it = list[i];
            if (it && !it.separator && ((it.icon && String(it.icon) !== "") || it.checked))
                return true;
        }
        return false;
    }

    function openAt(targetScreen: var, x: real, y: real, menuItems: var): void {
        if (targetScreen)
            root.screen = targetScreen;
        root.items = Array.isArray(menuItems) ? menuItems : [];
        root.anchorAbove = false;
        root.centerHorizontally = false;
        root.targetX = x;
        root.targetY = y;
        root.rendered = true;
        root.shown = true;
    }

    // Below a button of the bar.
    function openUnder(button: Item, menuItems: var): void {
        const window = button.QsWindow.window;
        root.openAt(window ? window.screen : null, button.mapToItem(null, 0, 0).x, Theme.barHeight + 6, menuItems);
    }

    function openAbove(targetScreen: var, centerX: real, bottomGap: real, menuItems: var): void {
        if (targetScreen)
            root.screen = targetScreen;
        root.items = Array.isArray(menuItems) ? menuItems : [];
        root.anchorAbove = true;
        root.centerHorizontally = true;
        root.targetX = centerX;
        root.bottomOffset = Math.max(10, Math.round(bottomGap));
        root.rendered = true;
        root.shown = true;
    }

    function close(): void {
        if (!root.shown)
            return;
        root.shown = false;
        root.dismissed();
    }

    onShownChanged: {
        if (root.shown) {
            hideTimer.stop();
            root.rendered = true;
            if (windowLoader.item)
                windowLoader.item.focusMenu();
        } else {
            hideTimer.restart();
        }
    }

    Timer {
        id: hideTimer
        interval: Theme.durationFast + 30
        onTriggered: {
            if (!root.shown) {
                root.rendered = false;
                Qt.callLater(gc);
            }
        }
    }

    Loader {
        id: windowLoader
        active: root.rendered && Boolean(root.items && root.items.length > 0)
        onLoaded: Qt.callLater(() => {
            if (item && root.shown)
                item.focusMenu();
        })
        sourceComponent: Component {
            PanelWindow {
                id: menuWin

            function focusMenu(): void {
                keyScope.forceActiveFocus();
            }

            readonly property int screenWidth: menuWin.screen ? menuWin.screen.width : 1920
            readonly property int screenHeight: menuWin.screen ? menuWin.screen.height : 1080
            readonly property int edgeMargin: 10

            readonly property int clampedX: {
                const w = Math.max(menuWin.implicitWidth, root.minWidth);
                const rawX = root.centerHorizontally ? (root.targetX - w / 2) : root.targetX;
                return Math.round(Math.max(menuWin.edgeMargin, Math.min(rawX, menuWin.screenWidth - w - menuWin.edgeMargin)));
            }

            readonly property int clampedY: {
                const h = Math.max(menuWin.implicitHeight, 40);
                return Math.round(Math.max(menuWin.edgeMargin, Math.min(root.targetY, menuWin.screenHeight - h - menuWin.edgeMargin)));
            }

            screen: root.screen

            WlrLayershell.namespace: Theme.panelLayerNamespace
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            anchors {
                top: !root.anchorAbove
                bottom: root.anchorAbove
                left: true
            }

            margins.left: menuWin.clampedX
            margins.top: root.anchorAbove ? 0 : menuWin.clampedY
            margins.bottom: root.anchorAbove ? root.bottomOffset : 0

            // -1 ignores other panels' exclusive zones so coordinates are always exact physical screen-edge pixels.
            exclusiveZone: -1
            color: "transparent"

            implicitWidth: Math.max(menuCard.implicitWidth, root.minWidth)
            implicitHeight: Math.max(menuCard.implicitHeight, 12)
            visible: root.rendered && Boolean(root.items && root.items.length > 0)

            HyprlandFocusGrab {
                windows: [menuWin]
                active: root.shown && menuWin.visible
                onCleared: root.close()
            }

            FocusScope {
                id: keyScope
                anchors.fill: parent
                focus: root.shown

                Keys.onEscapePressed: event => {
                    event.accepted = true;
                    root.close();
                }

                Rectangle {
                    id: menuCard

                    anchors.fill: parent
                    implicitWidth: Math.min(root.maxWidth, Math.max(root.minWidth, itemsColumn.implicitWidth + 16))
                    implicitHeight: itemsColumn.implicitHeight + 12

                    radius: Theme.cardRadius
                    color: Theme.popupBackground
                    clip: true

                    transformOrigin: root.anchorAbove ? Item.Bottom : Item.Top
                    opacity: root.shown ? 1.0 : 0.0
                    scale: root.shown ? 1.0 : 0.96

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.durationFast
                            easing.type: Easing.Bezier
                            easing.bezierCurve: Theme.easingCurve
                        }
                    }

                    Behavior on scale {
                        NumberAnimation {
                            duration: Theme.durationFast
                            easing.type: Easing.Bezier
                            easing.bezierCurve: Theme.easingCurve
                        }
                    }

                    Column {
                        id: itemsColumn

                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.topMargin: 6
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8

                        Repeater {
                            model: root.items

                            delegate: Item {
                                id: rowItem

                                required property int index
                                required property var modelData

                                readonly property bool isSeparator: Boolean(rowItem.modelData && rowItem.modelData.separator)
                                readonly property bool isEnabled: rowItem.modelData && rowItem.modelData.enabled !== undefined ? Boolean(rowItem.modelData.enabled) : true
                                readonly property bool isDestructive: Boolean(rowItem.modelData && rowItem.modelData.destructive)
                                readonly property bool isChecked: Boolean(rowItem.modelData && rowItem.modelData.checked)
                                readonly property string labelText: rowItem.modelData && rowItem.modelData.label ? String(rowItem.modelData.label) : ""
                                readonly property string iconGlyph: rowItem.modelData && rowItem.modelData.icon ? String(rowItem.modelData.icon) : ""
                                readonly property string iconFont: rowItem.modelData && rowItem.modelData.iconFamily ? String(rowItem.modelData.iconFamily) : Theme.iconFamily
                                readonly property string shortcutText: rowItem.modelData && rowItem.modelData.shortcut ? String(rowItem.modelData.shortcut) : ""
                                readonly property bool hovered: !rowItem.isSeparator && rowItem.isEnabled && rowMouse.containsMouse

                                width: itemsColumn.width
                                height: rowItem.isSeparator ? 7 : 28
                                implicitWidth: rowItem.isSeparator ? 0 : (labelMetric.implicitWidth + (root.hasAnyLeading ? 22 : 0) + (rowItem.shortcutText !== "" ? shortcutMetric.implicitWidth + 14 : 0) + 18)

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    height: 1
                                    visible: rowItem.isSeparator
                                    color: Theme.cardBorder
                                }

                                Rectangle {
                                    id: highlightBg
                                    anchors.fill: parent
                                    visible: !rowItem.isSeparator
                                    radius: Theme.radius
                                    color: {
                                        if (!rowItem.isEnabled)
                                            return "transparent";
                                        return rowMouse.containsPress ? Theme.fillPressed : rowMouse.containsMouse ? Theme.fillHover : "transparent";
                                    }
                                }

                                Text {
                                    id: leadingIcon
                                    anchors.left: parent.left
                                    anchors.leftMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: root.hasAnyLeading ? 14 : 0
                                    horizontalAlignment: Text.AlignHCenter
                                    visible: !rowItem.isSeparator && root.hasAnyLeading
                                    text: rowItem.iconGlyph !== "" ? rowItem.iconGlyph : (rowItem.isChecked ? Glyphs.check : "")
                                    font.family: rowItem.iconGlyph !== "" ? rowItem.iconFont : Theme.iconFamily
                                    font.weight: Font.Black
                                    font.pixelSize: 10
                                    color: {
                                        if (!rowItem.isEnabled)
                                            return Theme.textMuted;
                                        if (rowItem.isDestructive)
                                            return "#ff6b6b";
                                        return Theme.textSecondary;
                                    }
                                }

                                Text {
                                    id: labelMetric
                                    anchors.left: parent.left
                                    anchors.leftMargin: root.hasAnyLeading ? 28 : 8
                                    anchors.right: shortcutMetric.visible ? shortcutMetric.left : parent.right
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: !rowItem.isSeparator
                                    textFormat: Text.PlainText
                                    text: rowItem.labelText
                                    elide: Text.ElideRight
                                    font.family: Theme.sansFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: {
                                        if (!rowItem.isEnabled)
                                            return Theme.textMuted;
                                        if (rowItem.isDestructive)
                                            return "#ff6b6b";
                                        return Theme.textPrimary;
                                    }
                                }

                                Text {
                                    id: shortcutMetric
                                    anchors.right: parent.right
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: !rowItem.isSeparator && rowItem.shortcutText !== ""
                                    textFormat: Text.PlainText
                                    text: rowItem.shortcutText
                                    font.family: Theme.sansFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: Theme.textMuted
                                }

                                MouseArea {
                                    id: rowMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: !rowItem.isSeparator && rowItem.isEnabled
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                                    onClicked: {
                                        const data = rowItem.modelData;
                                        const idx = rowItem.index;
                                        root.shown = false;
                                        root.itemTriggered(data, idx);
                                        if (data && typeof data.action === "function")
                                            data.action();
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

