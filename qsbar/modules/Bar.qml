import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/config"
import "root:/components"
import "root:/services"

PanelWindow {
    id: root

    WlrLayershell.namespace: Theme.barLayerNamespace

    // The bar takes no keyboard unless something in a panel is waiting to be typed into.
    WlrLayershell.keyboardFocus: UiState.keyboardCapture ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // A layer surface is handed its namespace at creation and the protocol cannot rename one.
    visible: !namespaceReload.running

    required property var modelData

    // The fillets hang below the bar.
    readonly property int cornerSize: Settings.outerCorners ? Settings.outerCornerRadius : 0

    screen: modelData

    anchors {
        top: true
        left: true
        right: true
    }

    implicitHeight: Theme.barHeight + root.cornerSize
    exclusiveZone: Theme.barHeight
    color: "transparent"

    // Only the bar itself takes input.
    mask: Region {
        item: barArea
    }

    Timer {
        id: namespaceReload

        interval: 1
    }

    Connections {
        target: Theme

        function onBarLayerNamespaceChanged(): void {
            namespaceReload.restart();
        }
    }

    Item {
        id: barArea

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top

        height: Theme.barHeight

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right

            y: -Settings.barRadius
            height: parent.height + Settings.barRadius
            radius: Settings.barRadius
            color: Theme.barBackground
        }

        Row {
            id: leftGroup

            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -6
            spacing: Theme.moduleSpacing
            opacity: 0

            Workspaces {
            }

            WindowTitle {
            }
        }

        Clock {
            id: centerGroup

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -6
            opacity: 0
        }

        Row {
            id: rightGroup

            anchors.right: parent.right
            anchors.rightMargin: 5
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -6
            spacing: Theme.moduleSpacing
            opacity: 0

            TrayDrawer {
            }

            Loader {
                active: Recording.active
                visible: active
                source: "root:/modules/RecordingIndicator.qml"
            }

            IdleToggle {
            }

            Loader {
                active: Settings.showKeyboardLock === true
                visible: active
                source: "root:/modules/KeyboardLockIndicator.qml"
            }

            Volume {
            }

            // The remaining optional modules, off until switched on in bar settings, through a Loader rather than a visible binding.
            Loader {
                active: Settings.showVpn || (Settings.showNetwork && Network.vpnConnected)
                visible: active
                source: "root:/modules/VpnIndicator.qml"
            }

            Loader {
                active: Settings.showNetwork
                visible: active
                source: "root:/modules/NetworkIndicator.qml"
            }

            Loader {
                active: Settings.showBluetooth
                visible: active
                source: "root:/modules/BluetoothIndicator.qml"
            }

            Loader {
                active: Settings.showBattery
                visible: active
                source: "root:/modules/BatteryIndicator.qml"
            }

            NotificationBell {
            }

            DateField {
            }
        }

        Shelf {
            anchors.fill: parent
            monitor: root.screen ? root.screen.name : ""
            clock: centerGroup
        }
    }

    OuterCorner {
        anchors.left: parent.left
        anchors.top: barArea.bottom

        size: root.cornerSize
        fillColor: Theme.barBackground
        centreRight: false
    }

    OuterCorner {
        anchors.right: parent.right
        anchors.top: barArea.bottom

        size: root.cornerSize
        fillColor: Theme.barBackground
        centreRight: true
    }

    component EntranceAnimation: SequentialAnimation {
        required property Item item
        required property int delay

        running: true

        PauseAnimation {
            duration: delay
        }

        ParallelAnimation {
            NumberAnimation {
                target: item
                property: "opacity"
                to: 1
                duration: Theme.durationSlow
                easing.type: Easing.Bezier
                easing.bezierCurve: Theme.easingCurve
            }
            NumberAnimation {
                target: item
                property: "anchors.verticalCenterOffset"
                to: 0
                duration: Theme.durationSlow
                easing.type: Easing.Bezier
                easing.bezierCurve: Theme.easingCurve
            }
        }
    }

    EntranceAnimation {
        item: leftGroup
        delay: 0
    }

    EntranceAnimation {
        item: centerGroup
        delay: 90
    }

    EntranceAnimation {
        item: rightGroup
        delay: 180
    }
}
