pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "root:/config"
import "root:/services"

// What Alt+Tab shows: the app icons of the windows on this monitor and the title of the picked one.
// hypr/hyprland/switcher.lua has the keys and the list, and says what to draw through a Hyprland event.
Scope {
    id: scope

    property var addresses: []
    property int index: 0

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name !== "custom")
                return;
            const [name, index, ...addresses] = event.data.split(" ");
            if (name !== "qsbar-switcher")
                return;
            scope.index = Number(index) || 0;
            // The same list again would load every icon again.
            if (addresses.join() !== scope.addresses.join())
                scope.addresses = addresses;
        }
    }

    LazyLoader {
        active: scope.addresses.length > 0

        PanelWindow {
            id: root

            readonly property int iconSize: 64
            readonly property int cellSize: root.iconSize + 24
            readonly property int columns: Math.max(1, Math.min(scope.addresses.length, Math.floor((root.screen ? root.screen.width : 1920) * 0.8 / root.cellSize)))

            readonly property var windows: {
                const byAddress = {};
                for (const toplevel of ToplevelManager.toplevels.values) {
                    if (toplevel.HyprlandToplevel)
                        byAddress["0x" + toplevel.HyprlandToplevel.address] = toplevel;
                }
                return scope.addresses.map(address => byAddress[address] || null);
            }
            readonly property var picked: root.windows[scope.index] || null

            WlrLayershell.namespace: Theme.panelLayerNamespace
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            // No anchors, so it sits in the middle of the monitor in use, and the pointer goes through it.
            exclusiveZone: -1
            color: "transparent"
            mask: Region {}

            implicitWidth: card.width
            implicitHeight: card.height

            Rectangle {
                id: card

                width: Math.max(grid.width, 260) + 24
                height: grid.height + title.height + 34
                radius: Theme.cardRadius
                color: Theme.popupBackground
                border.width: 1
                border.color: Theme.cardBorder

                opacity: 0
                Component.onCompleted: opacity = 1

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.durationFast
                        easing.type: Easing.Bezier
                        easing.bezierCurve: Theme.easingCurve
                    }
                }

                Rectangle {
                    x: grid.x + scope.index % root.columns * root.cellSize
                    y: grid.y + Math.floor(scope.index / root.columns) * root.cellSize
                    width: root.cellSize
                    height: root.cellSize
                    radius: Theme.cardRadius
                    color: Theme.fillPressed

                    Behavior on x {
                        NumberAnimation {
                            duration: Theme.durationFast
                            easing.type: Easing.Bezier
                            easing.bezierCurve: Theme.easingCurve
                        }
                    }
                    Behavior on y {
                        NumberAnimation {
                            duration: Theme.durationFast
                            easing.type: Easing.Bezier
                            easing.bezierCurve: Theme.easingCurve
                        }
                    }
                }

                Grid {
                    id: grid

                    anchors.top: parent.top
                    anchors.topMargin: 12
                    anchors.horizontalCenter: parent.horizontalCenter
                    columns: root.columns

                    Repeater {
                        model: root.windows

                        delegate: Item {
                            id: cell

                            required property var modelData

                            readonly property string appId: cell.modelData ? cell.modelData.appId : ""

                            width: root.cellSize
                            height: root.cellSize

                            Image {
                                anchors.centerIn: parent
                                width: root.iconSize
                                height: root.iconSize
                                source: PlankService.resolveIcon(PlankService.lookupEntry(cell.appId), cell.appId)
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                cache: false
                                sourceSize.width: root.iconSize
                                sourceSize.height: root.iconSize
                            }
                        }
                    }
                }

                Text {
                    id: title

                    anchors.top: grid.bottom
                    anchors.topMargin: 10
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width - 32

                    textFormat: Text.PlainText
                    text: root.picked ? root.picked.title || root.picked.appId : ""
                    color: Theme.textPrimary
                    font.family: Theme.sansFamily
                    font.pixelSize: Theme.fontSize
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }
    }
}
