import QtQuick
import "root:/config"
import "root:/components"
import "root:/services"

BarButton {
    id: root

    highlighted: bluetoothPopup.shown

    onPrimaryClicked: bluetoothPopup.toggle()
    onSecondaryClicked: contextMenu.openUnder(root, [
        {
            label: "Bluetooth settings",
            icon: Glyphs.gear,
            action: () => UiState.settingsPageAsked("bluetooth")
        }
    ])

    ContextMenu {
        id: contextMenu
    }

    IconStack {
        glyph: Glyphs.bluetooth
        glyphFamily: Theme.brandFamily
        glyphSize: Theme.iconSize + 1

        Text {
            anchors.centerIn: parent
            height: Theme.barHeight
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter

            // Font Awesome Free keeps bluetooth in Brands rather than Solid.
            text: Glyphs.bluetooth
            font.family: Theme.brandFamily
            font.pixelSize: Theme.iconSize + 1

            color: {
                if (!Bluetooth.available || !Bluetooth.powered)
                    return Theme.textMuted;
                return Bluetooth.anyConnected ? Theme.accent : Theme.textPrimary;
            }

            Behavior on color {
                ColorAnimation {
                    duration: Theme.durationBase
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.easingCurve
                }
            }
        }
    }

    BarPopup {
        id: bluetoothPopup

        anchorItem: root
        alignRight: true

        warm: root.containsMouse

        // The brief read the indicator lives on lists nothing paired or nearby.
        readonly property bool wantsDetail: bluetoothPopup.prepared || bluetoothPopup.settled

        onWantsDetailChanged: Bluetooth.popupDetailed = bluetoothPopup.wantsDetail

        Loader {
            asynchronous: true
            active: bluetoothPopup.live

            sourceComponent: BluetoothPanel {
                // The list only animates its height once the panel is standing still.
                animated: bluetoothPopup.settled
            }
        }
    }

    BarTooltip {
        anchorItem: root
        shown: root.containsMouse && !bluetoothPopup.shown && !contextMenu.shown
        text: Bluetooth.summary
    }
}
